// sendText: Beacon's automatic text messages (SOS, walked into a dangerous area, stopped on the way back,
// "you've been added"), sent with Twilio so she doesn't have to press send.
// Only this app can call it (App Check), only signed-in travelers, at most LIMIT_PER_DAY texts each a day,
// and only the fixed wording in texts.js. The text itself isn't stored; the daily count is.
// Twilio keys live in Secret Manager: firebase functions:secrets:set TWILIO_SID / TWILIO_TOKEN / TWILIO_FROM
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { defineSecret } from "firebase-functions/params";
import { initializeApp } from "firebase-admin/app";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { buildText, buildPush, LIMIT_PER_DAY } from "./texts.js";
import { staySafe, plainText, extractPrompt, readAreas, ringFrom, slugOf, searchQuestion, listPrompt, readSearched, mergeAreas } from "./areas.js";

initializeApp();
// Google AI Studio key, never sent to browsers. Since 2026-11-28 its project has billing (David added it for
// Google Search lookups), so every call with it costs a little: the only callers are researchAreas' two steps.
const GEMINI = defineSecret("GEMINI_KEY");
const SID = defineSecret("TWILIO_SID"), TOKEN = defineSecret("TWILIO_TOKEN"), FROM = defineSecret("TWILIO_FROM");

export const sendText = onCall({ secrets: [SID, TOKEN, FROM], enforceAppCheck: true, region: "us-central1", maxInstances: 5 }, async (req) => {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Sign in first.");
  const { kind, ...fields } = req.data || {};
  const text = buildText(kind, fields);
  if (text.error) throw new HttpsError("invalid-argument", `Bad ${text.error}.`);

  await countToday(uid, text.to.length);

  const auth = "Basic " + Buffer.from(`${SID.value()}:${TOKEN.value()}`).toString("base64");
  const sent = [], failed = [];
  for (const to of text.to) {
    const r = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${SID.value()}/Messages.json`, {
      method: "POST", headers: { Authorization: auth, "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ To: to, From: FROM.value(), Body: text.body }),
    }).catch(() => null);
    (r?.ok ? sent : failed).push(to);
    if (!r?.ok) console.warn("twilio", r?.status, (await r?.json().catch(() => ({})))?.code);
  }
  if (!sent.length) throw new HttpsError("unavailable", "The text service didn't take it.");
  return { sent, failed };
});

// Daily cap, counted before sending (textLimits/{uid}; the Firestore rules give apps no access to it).
async function countToday(uid, n) {
  const day = new Date().toISOString().slice(0, 10), ref = getFirestore().doc(`textLimits/${uid}`);
  await getFirestore().runTransaction(async (t) => {
    const d = (await t.get(ref)).data();
    const used = d?.day === day ? d.count : 0;
    if (used + n > LIMIT_PER_DAY) throw new HttpsError("resource-exhausted", "Too many alerts today.");
    t.set(ref, { day, count: used + n, updated: FieldValue.serverTimestamp() });
  });
}

// alertFamily: a push notification to her trusted people who turned on alerts on their family page
// (trips/{tripId}/watchers/{uid}: their browser's push token and the share they opened). Free, no texts.
// Only the trip's owner can send, only Beacon's fixed wording, and only to links that are still on.
export const alertFamily = onCall({ enforceAppCheck: true, region: "us-central1", maxInstances: 5 }, async (req) => {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Sign in first.");
  const { kind, tripId, ...fields } = req.data || {};
  if (typeof tripId !== "string" || !/^[A-Za-z0-9-]{8,64}$/.test(tripId)) throw new HttpsError("invalid-argument", "Bad trip.");
  const db = getFirestore(), trip = await db.doc(`trips/${tripId}`).get();
  if (!trip.exists || trip.data().ownerUid !== uid) throw new HttpsError("permission-denied", "Not your trip.");
  const push = buildPush(kind, { ...fields, name: trip.data().travelerName || fields.name });
  if (push.error) throw new HttpsError("invalid-argument", `Bad ${push.error}.`);

  const watchers = (await db.collection(`trips/${tripId}/watchers`).get()).docs;
  const live = [];
  for (const w of watchers) {
    const share = await db.doc(`shares/${w.data().shareId}`).get();
    if (share.exists && share.data().tripId === tripId && !share.data().revoked) live.push(w);
  }
  if (!live.length) return { sent: 0 };
  await countToday(uid, live.length);
  const res = await getMessaging().sendEach(live.map((w) => ({
    token: w.data().token,
    webpush: {
      notification: { title: push.title, body: push.body, tag: `beacon-${kind}`, renotify: true, requireInteraction: kind === "sos" },
      data: { link: `https://homeward-6999c.web.app/f/${w.data().shareId}` },
      fcmOptions: { link: `https://homeward-6999c.web.app/f/${w.data().shareId}` },
    },
  })));
  // Tokens the browser threw away: forget them.
  await Promise.all(res.responses.map((r, i) => (!r.success && /registration-token-not-registered|invalid-argument/.test(r.error?.code || "") ? live[i].ref.delete() : null)));
  return { sent: res.successCount };
});

// ---------- Gemini (the key in Secret Manager) ----------
// Only researchAreas calls it. The app's own AI answers go through Firebase AI Logic (web/js/ai.js), not here.
const MODEL = "gemini-3.5-flash-lite", AI_PER_DAY = 300;
async function gemini(parts) {
  const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent?key=${encodeURIComponent(GEMINI.value())}`, {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ contents: [{ parts }] }),
    signal: AbortSignal.timeout(30000), // the whole function has 180 s; never wait on one answer that long
  }).catch(() => { throw new HttpsError("unavailable", "The AI didn't answer."); });
  const d = await r.json().catch(() => ({}));
  if (r.status === 429) throw new HttpsError("resource-exhausted", "The free AI is busy. Try again in a minute.");
  if (!r.ok) throw new HttpsError("unavailable", "The AI didn't answer.");
  return (d.candidates?.[0]?.content?.parts || []).map((p) => p.text || "").join("").trim();
}
async function countAi(uid) {
  const day = new Date().toISOString().slice(0, 10), ref = getFirestore().doc(`aiLimits/${uid}`);
  await getFirestore().runTransaction(async (t) => {
    const d = (await t.get(ref)).data(), used = d?.day === day ? d.count : 0;
    if (used >= AI_PER_DAY) throw new HttpsError("resource-exhausted", "Too many AI questions today.");
    t.set(ref, { day, count: used + 1 });
  });
}

// ---------- Areas to avoid at night, researched per city (areas.js has the rules) ----------
const UA = { "User-Agent": "BeaconSafetyApp/1.0 (https://homeward-6999c.web.app)" };
const pause = (ms) => new Promise((r) => setTimeout(r, ms));
const getJson = (url) => fetch(url, { headers: UA, signal: AbortSignal.timeout(15000) })
  .then((r) => { if (!r.ok) console.warn("fetch", r.status, url.slice(0, 90)); return r.ok ? r.json() : null; })
  .catch((e) => { console.warn("fetch failed", String(e).slice(0, 80), url.slice(0, 90)); return null; });
const AREAS_VERSION = 12; // bump to research every city again after the rules change

async function wikivoyage(city) {
  const out = [], titles = [city];
  const sub = await getJson(`https://en.wikivoyage.org/w/api.php?action=query&list=prefixsearch&pssearch=${encodeURIComponent(city + "/")}&pslimit=8&format=json`);
  for (const p of sub?.query?.prefixsearch || []) if (p.title.startsWith(`${city}/`)) titles.push(p.title);
  for (const title of titles.slice(0, 7)) {
    const d = await getJson(`https://en.wikivoyage.org/w/api.php?action=parse&page=${encodeURIComponent(title)}&redirects=1&prop=wikitext&format=json&formatversion=2`);
    const text = plainText(staySafe(d?.parse?.wikitext));
    if (text.length > 80) out.push({ site: "en.wikivoyage.org", url: `https://en.wikivoyage.org/wiki/${encodeURIComponent(title.replace(/ /g, "_"))}`, type: "traveler", text });
  }
  return out;
}
async function ukAdvice(city, country) {
  const slug = country.toLowerCase().replace(/[^a-z]+/g, "-").replace(/^-|-$/g, "");
  const d = await getJson(`https://www.gov.uk/api/content/foreign-travel-advice/${slug}`);
  const parts = (d?.details?.parts || []).filter((p) => /safety|regional/.test(p.slug));
  // Only the paragraphs that name the city: the rest is about the whole country.
  const paras = parts.flatMap((p) => String(p.body).split(/<\/p>|<\/li>/)).map(plainText).filter((t) => t.toLowerCase().includes(city.toLowerCase()));
  return paras.length ? [{ site: "gov.uk", url: `https://www.gov.uk/foreign-travel-advice/${slug}/safety-and-security`, type: "official", text: paras.join(" ") }] : [];
}
// Tries the map search string, then the name, then the name without words like "shopping district"
// (OpenStreetMap knows "Saara", not "Saara shopping district").
async function shapeOf(a, city, center) {
  const plain = a.name.replace(/\b(shopping|district|area|neighbou?rhood|region|zone|surroundings?|vicinity)\b/gi, "").replace(/\s+/g, " ").trim();
  // OpenStreetMap often has the street's bare name ("Herzl", "הרצל"), without the word for street.
  const bare = (x) => String(x || "").replace(/\b(street|st\.?|road|rd\.?|avenue|ave\.?|boulevard|blvd\.?)(?=\s|,|$)/gi, "").replace(/רחוב|שדרות|שכונת/g, "").replace(/\s+/g, " ").replace(/^[\s,]+|[\s,]+$/g, "").trim();
  for (const q of [...new Set([a.place, a.name, plain, bare(a.place), bare(a.name)].filter(Boolean))]) {
    const r = await shapeFor(q, city, center);
    if (r !== undefined) return r;
    await pause(1100);
  }
  return null;
}
// undefined = not found (try another name); null = found but too big; ring otherwise.
async function shapeFor(place, city, center) {
  const d = 0.25, vb = center ? `&viewbox=${center[1] - d},${center[0] + d},${center[1] + d},${center[0] - d}&bounded=1` : "";
  const hit = (await getJson(`https://nominatim.openstreetmap.org/search?format=jsonv2&limit=1&polygon_geojson=1&polygon_threshold=0.0002&accept-language=en${vb}&q=${encodeURIComponent(`${place}, ${city}`)}`))?.[0];
  if (!hit) return undefined;
  // A neighbourhood or park outline that's too big stays out (no whole districts), rather than shrinking to a dot.
  if (/Polygon/.test(hit.geojson?.type || "")) return ringFrom(hit.geojson);
  return ringFrom(hit.geojson) || ringFrom({ type: "Point", coordinates: [+hit.lon, +hit.lat] });
}

// One Google Search lookup for a city (Gemini's Google Search tool; paid per search). Costs money, so: at most
// SEARCHES_PER_DAY cities a day for everyone together (searchLimits/{day}), and one city is asked again only
// after its 14 days. Returns null when no search ran (cap reached, the call failed), so the city is
// tried again later; [] when Google Search ran and found nothing Beacon may show.
// One lookup makes about 8 searches; 20 cities a day stays near the 5,000 free searches a month.
const SEARCHES_PER_DAY = 20, SEARCH_MODEL = "gemini-3.8-flash"; // Flash-Lite answers from memory instead of searching
async function searchedAreas(city, country) {
  const key = GEMINI.value();
  const day = new Date().toISOString().slice(0, 10), ref = getFirestore().doc(`searchLimits/${day}`);
  const allowed = await getFirestore().runTransaction(async (t) => {
    const used = (await t.get(ref)).data()?.count || 0;
    if (used >= SEARCHES_PER_DAY) return false;
    t.set(ref, { count: used + 1 });
    return true;
  });
  if (!allowed) { console.warn("search cap reached", day); return null; }
  // Step 1: the question, with Google Search. An answer with no search behind it is thrown away (one more try).
  for (let attempt = 0; attempt < 2; attempt++) {
    const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${SEARCH_MODEL}:generateContent?key=${encodeURIComponent(key)}`, {
      method: "POST", headers: { "Content-Type": "application/json" }, signal: AbortSignal.timeout(80000),
      body: JSON.stringify({ contents: [{ parts: [{ text: searchQuestion(city, country, day) }] }], tools: [{ google_search: {} }] }),
    }).catch(() => null);
    const d = r?.ok ? await r.json().catch(() => null) : null;
    if (!d) { console.warn("search failed", r?.status, r && !r.ok ? (await r.text().catch(() => "")).slice(0, 200) : ""); continue; }
    const c = d.candidates?.[0], meta = c?.groundingMetadata || {}, report = (c?.content?.parts || []).map((p) => p.text || "").join("");
    console.log("search " + JSON.stringify({ city, queries: (meta.webSearchQueries || []).length, pages: (meta.groundingChunks || []).length, chars: report.length }));
    if (!(meta.groundingChunks || []).length || !report) continue;
    // Step 2: the report -> a list (the small model, no search).
    return readSearched(await gemini([{ text: listPrompt(city, country, report) }]), meta.groundingChunks, meta.groundingSupports);
  }
  return null;
}

// researchAreas: {city, country} -> {areas: [{name, why, fromHour, toHour, sources, official, ring: [[lat, lng]]}]}.
// Cached for everyone in cityAreas/{city--country} for 14 days (the rules give apps no access to it).
export const researchAreas = onCall({ secrets: [GEMINI], enforceAppCheck: true, region: "us-central1", maxInstances: 3, timeoutSeconds: 180 }, async (req) => {
  if (!req.auth?.uid) throw new HttpsError("unauthenticated", "Sign in first.");
  const city = String(req.data?.city || "").trim().slice(0, 80), country = String(req.data?.country || "").trim().slice(0, 80);
  if (!city || !country) throw new HttpsError("invalid-argument", "City and country, please.");
  const ref = getFirestore().doc(`cityAreas/${slugOf(city, country)}`), cached = (await ref.get()).data();
  // 14 days when Google Search ran for the city; 6 hours when it didn't (cap reached, or the model didn't search).
  if (cached?.v === AREAS_VERSION && Date.now() - cached.savedAt < (cached.searched === false ? 6 * 3600e3 : 14 * 864e5)) return { areas: JSON.parse(cached.areasJson), cached: true, partial: cached.searched === false };
  await countAi(req.auth.uid);

  const deadline = Date.now() + 150_000; // stop shaping areas in time to save what was found (timeout is 180 s)
  // The city must be on the map before anything paid runs: made-up names never use up the day's searches.
  const c = (await getJson(`https://nominatim.openstreetmap.org/search?format=jsonv2&limit=1&q=${encodeURIComponent(`${city}, ${country}`)}`))?.[0];
  if (!c) return { areas: [], cached: false, partial: true, info: { sources: [], found: [], kept: 0 } };
  const center = [+c.lat, +c.lon];
  const sources = [...(await wikivoyage(city)), ...(await ukAdvice(city, country))].map((s, i) => ({ ...s, id: `S${i + 1}` }));
  // Areas with a checked quote from the free sources first, then what Google Search turns up.
  const checked = sources.length ? readAreas(await gemini([{ text: extractPrompt(city, country, sources) }]).catch(() => ""), sources) : [];
  const searched = await searchedAreas(city, country).catch((e) => { console.warn("search error", String(e).slice(0, 120)); return null; });
  const found = mergeAreas(checked, searched || []), areas = [];
  if (found.length) {
    for (const a of found) {
      if (Date.now() > deadline) break; // keep what's shaped so far rather than lose it all to the timeout
      await pause(1100); // Nominatim: at most one request a second
      const ring = await shapeOf(a, city, center);
      if (ring) areas.push({ ...a, city, ring });
    }
  }
  console.log("areas", city, { sources: sources.length, checked: checked.length, searched: searched?.length ?? "not run", kept: areas.length });
  if (!sources.length && !searched) return { areas: [], cached: false, partial: true, info: { sources: [], found: [], kept: 0 } }; // nothing answered: don't cache
  await ref.set({ v: AREAS_VERSION, city, country, searched: searched !== null, savedAt: Date.now(), sources: sources.map((s) => s.url), areasJson: JSON.stringify(areas) });
  // partial: Google Search didn't run (cap reached or it failed), so the phone asks again in an hour, not 14 days.
  return { areas, cached: false, partial: searched === null, info: { sources: sources.map((x) => x.url), found: found.map((x) => x.name), kept: areas.length } };
});

// ---------- Ask Beacon online: Gemini with Google Search (David said yes to the paid key for this, 2026-11-30) ----------
// askBeacon: {question, city, country, facts, earlier} -> {text, searched, sources: [{title, url}]}.
// Each answer makes a few Google searches, which cost money past the monthly free amount, so: at most
// ASK_PER_PERSON answers a day each and ASK_PER_DAY for everyone together (askLimits/). Over a cap, or when the
// call fails, it throws and the app answers with its own hybrid model instead. Nothing is stored but the counts.
const ASK_PER_PERSON = 30, ASK_PER_DAY = 100;
async function countAsk(uid) {
  const day = new Date().toISOString().slice(0, 10), db = getFirestore(), mine = db.doc(`askLimits/${uid}`), all = db.doc(`askLimits/_all-${day}`);
  await db.runTransaction(async (t) => {
    const [m, a] = await Promise.all([t.get(mine), t.get(all)]);
    const used = m.data()?.day === day ? m.data().count : 0, total = a.data()?.count || 0;
    if (used >= ASK_PER_PERSON || total >= ASK_PER_DAY) throw new HttpsError("resource-exhausted", "Enough searched answers for today.");
    t.set(mine, { day, count: used + 1 }); t.set(all, { count: total + 1 });
  });
}
export function askPrompt({ question, city, country, facts, earlier, today }) {
  return `You are Beacon, a calm, practical companion for someone traveling${city ? ` in ${city}${country ? `, ${country}` : ""}` : ""}. Today is ${today}.
Use Google Search for anything that depends on what is true now or locally: whether a place or neighbourhood is safe, opening hours, transport, strikes, events, scams, local rules.
- For places to get help near her, phone numbers, distances and areas to avoid, use the FACTS below: copy names and numbers exactly and never invent one.
- Be short: the answer first, then what to do. At most 2 short sentences, 40 words in all. Plain words, no headings, no markdown, no links, no lists.
- Only when she asks how to get to a place: tell her to type its name and Beacon shows the walking route around areas to avoid.
- Never refuse a travel or safety question. Talk to her directly and never mention "the facts" or that you searched.
FACTS
${facts || "(none saved)"}
EARLIER
${earlier || "(nothing yet)"}
QUESTION: ${question}`;
}
export const askBeacon = onCall({ secrets: [GEMINI], enforceAppCheck: true, region: "us-central1", maxInstances: 5, timeoutSeconds: 60 }, async (req) => {
  if (!req.auth?.uid) throw new HttpsError("unauthenticated", "Sign in first.");
  const cut = (v, n) => String(v || "").trim().slice(0, n);
  const question = cut(req.data?.question, 400);
  if (!question) throw new HttpsError("invalid-argument", "A question, please.");
  await countAsk(req.auth.uid);
  const prompt = askPrompt({ question, city: cut(req.data?.city, 80), country: cut(req.data?.country, 80), facts: cut(req.data?.facts, 4000), earlier: cut(req.data?.earlier, 1500), today: new Date().toISOString().slice(0, 10) });
  const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${SEARCH_MODEL}:generateContent?key=${encodeURIComponent(GEMINI.value())}`, {
    method: "POST", headers: { "Content-Type": "application/json" }, signal: AbortSignal.timeout(40000),
    body: JSON.stringify({ contents: [{ parts: [{ text: prompt }] }], tools: [{ google_search: {} }] }),
  }).catch(() => null);
  const d = r?.ok ? await r.json().catch(() => null) : null;
  if (!d) { console.warn("ask failed", r?.status); throw new HttpsError("unavailable", "The AI didn't answer."); }
  const c = d.candidates?.[0], meta = c?.groundingMetadata || {};
  const text = (c?.content?.parts || []).map((p) => p.text || "").join("").replace(/\s*\[\d+(?:,\s*\d+)*\]/g, "").trim();
  if (!text) throw new HttpsError("unavailable", "The AI didn't answer.");
  const sources = (meta.groundingChunks || []).map((g) => ({ title: String(g.web?.title || "").slice(0, 80), url: String(g.web?.uri || "") })).filter((s) => s.title && /^https:\/\//.test(s.url)).slice(0, 3);
  console.log("ask " + JSON.stringify({ queries: (meta.webSearchQueries || []).length, pages: (meta.groundingChunks || []).length, chars: text.length }));
  return { text, searched: (meta.webSearchQueries || []).length > 0, sources };
});
