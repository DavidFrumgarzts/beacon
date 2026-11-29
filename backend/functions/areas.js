// Areas to avoid at night for a city, from free sources (David, 2026-11-27: "whatever is free"): Wikivoyage's
// "Stay safe" sections (written by travelers, often linking official advice) and the UK government's travel advice.
// Citizen has no free API, Reddit blocks automated reads, X and Google Search grounding cost money: not used.
// The free Gemini key only picks places out of these texts. Safeguards, because this names real places:
//   - every area needs an exact quote that really appears in a fetched source (checked here, word for word);
//   - never an area described by who lives there (religion, ethnicity, caste, migrants, poverty);
//   - a named neighbourhood may show, but no whole districts (more than 6 km² on the map; it was 1.5 km² until
//     2026-11-29, which dropped ordinary neighbourhoods; David asked for them to show);
//   - only areas an official source names may alert her people by themselves ("official"); a travel guide alone
//     colours the map and steers the route.
// Since 2026-11-28 a second step asks Gemini with Google Search (paid per search, David's choice) what is reported
// about the city in English and in its own language: searchQuestion, listPrompt and readSearched below. Google Search gives
// links, not page text, so those areas can't be checked word for word: they need a found page behind the
// sentence that names them, at least two different sites behind the report, keep the other safeguards, and never alert her people by themselves.
// Pure logic; index.js (researchAreas) fetches, asks, finds the places on OpenStreetMap and caches per city.

export const MAX_AREAS = 8;
const MAX_KM2 = 6;
const IDENTITY = /\b(muslim|hindu|jewish|christian|sikh|buddhist|islamic|ethnic|caste|dalit|immigrants?|migrants?|refugees?|roma|gypsy|gypsies|tribal|poor|poverty|slums?)\b/i;

export const slugOf = (city, country) => `${city}--${country}`.toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/[^a-z0-9-]+/g, "-").replace(/^-|-$/g, "").slice(0, 100);

// The "Stay safe" section of a Wikivoyage page's wikitext ("" if none).
export function staySafe(wikitext) {
  const m = String(wikitext || "").match(/\n==\s*Stay safe\s*==\s*\n([\s\S]*?)(?=\n==[^=]|$)/i);
  return m ? m[1] : "";
}
// Wikitext or HTML -> plain sentences.
export function plainText(s) {
  return String(s || "")
    .replace(/\{\{warningbox\|([^|}]*)[^}]*\}\}/gi, "$1 ")
    .replace(/\{\{[^{}]*\}\}/g, " ").replace(/\[\[(?:File|Image):[^\]]*\]\]/gi, " ")
    .replace(/\[\[(?:[^|\]]*\|)?([^\]]*)\]\]/g, "$1").replace(/\[https?:\/\/\S+ ([^\]]*)\]/g, "$1")
    .replace(/'{2,}/g, "").replace(/<[^>]+>/g, " ").replace(/^=+\s*|\s*=+$/gm, "")
    .replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&#39;|&rsquo;/g, "'").replace(/\s+/g, " ").trim();
}

// sources: [{id, site, url, type: "official"|"traveler", text}]
export function extractPrompt(city, country, sources) {
  const blocks = sources.map((s) => `[${s.id}] ${s.site} (${s.type === "official" ? "official government advice" : "travel guide written by travelers"})\n${s.text.slice(0, 9000)}`).join("\n\n");
  return `Below are safety texts about ${city}, ${country}. Find SPECIFIC places in ${city} that these texts warn travelers about, especially at night: a street, a square, a station or bus stand area, a park, a beach, a bridge, a road, or a named neighbourhood. Not the whole city and not large regions.
Use ONLY these texts. For each place, copy one or two short exact quotes (3 to 25 words, copied character for character) from the text that names the place and the problem. Never choose or describe a place by who lives there (religion, ethnicity, caste, migrants, poverty); only by the reported problem (robbery, pickpocketing, assault, scams, armed violence, an isolated road).
Give a search string that finds the place on a map, what happens there in one short sentence, and the hours it applies (0-23; 21 to 5 if the text only says "at night"; 0 to 24 if always).
Return ONLY JSON, at most ${MAX_AREAS} places, or {"areas":[]} if the texts name no specific place:
{"areas":[{"name":"","place":"","why":"","fromHour":21,"toHour":5,"evidence":[{"source":"S1","quote":""}]}]}

${blocks}`;
}

const GENERIC = new Set(["street", "road", "area", "areas", "district", "station", "park", "beach", "square", "avenue", "market", "bridge", "neighbourhood", "neighborhood", "around", "near", "city", "centre", "center", "rua", "avenida", "praca", "lagoon", "lake"]);
const norm = (s) => String(s || "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/[^a-z0-9]+/g, " ").trim();
const str = (x, max) => (typeof x === "string" ? x.replace(/\s+/g, " ").trim().slice(0, max) : "");
const hour = (h, d) => (Number.isInteger(h) && h >= 0 && h <= 24 ? h : d);
const slug = (s) => norm(s).replace(/ /g, "-").slice(0, 60);

// The model's answer -> [{id, name, place, why, fromHour, toHour, sources: [{url, site, type, quote}], official}].
export function readAreas(text, sources) {
  const t = String(text || ""), a = t.indexOf("{"), b = t.lastIndexOf("}");
  let list; try { list = JSON.parse(t.slice(a, b + 1)).areas; } catch { return []; }
  if (!Array.isArray(list)) return [];
  const byId = new Map(sources.map((s) => [s.id, { ...s, normText: norm(s.text) }]));
  const out = [];
  for (const x of list) {
    const name = str(x?.name, 80), place = str(x?.place, 120) || name, why = str(x?.why, 200);
    if (!name || IDENTITY.test(`${name} ${why}`)) continue;
    const used = new Map();
    for (const e of Array.isArray(x.evidence) ? x.evidence : []) {
      const s = byId.get(e?.source), q = norm(e?.quote);
      if (!s || used.has(s.site) || q.split(" ").length < 3 || !s.normText.includes(q)) continue;
      used.set(s.site, { url: s.url, site: s.site, type: s.type, quote: str(e.quote, 300) });
    }
    if (!used.size) continue;
    const srcs = [...used.values()];
    // At least one quote must name the place itself, not just say "at night, be careful".
    const words = norm(`${name} ${place}`).split(" ").filter((w) => w.length >= 4 && !GENERIC.has(w));
    if (!words.length || !srcs.some((s) => words.some((w) => ` ${norm(s.quote)} `.includes(` ${w} `)))) continue;
    out.push({ id: slug(name), name, place, why, fromHour: hour(x.fromHour, 21), toHour: hour(x.toHour, 5), sources: srcs, official: srcs.some((s) => s.type === "official") });
    if (out.length === MAX_AREAS) break;
  }
  return out;
}

export function areaKm2(ring) {
  const lat0 = ring[0][0], kx = 111.32 * Math.cos((lat0 * Math.PI) / 180), ky = 110.54;
  let s = 0;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) s += (ring[j][1] * kx) * (ring[i][0] * ky) - (ring[i][1] * kx) * (ring[j][0] * ky);
  return Math.abs(s / 2);
}

// OpenStreetMap GeoJSON ([lng, lat]) -> ring of [lat, lng], or null when it's a whole district.
// Polygon: outline (max 40 points). Street: a band 40 m either side. Point: a ~300 m square.
export function ringFrom(geo) {
  let ring = null;
  const thin = (pts) => { const step = Math.ceil(pts.length / 40); return pts.filter((_, i) => i % step === 0).slice(0, 40); };
  if (geo?.type === "Polygon") ring = thin(geo.coordinates[0].map(([x, y]) => [y, x]));
  else if (geo?.type === "MultiPolygon") ring = thin(geo.coordinates.map((p) => p[0].map(([x, y]) => [y, x])).reduce((a, b) => (areaKm2(b) > areaKm2(a) ? b : a)));
  else if (geo?.type === "LineString" || geo?.type === "MultiLineString") ring = band(thin((geo.type === "LineString" ? geo.coordinates : geo.coordinates.flat()).map(([x, y]) => [y, x])), 40);
  else if (geo?.type === "Point") {
    const [x, y] = geo.coordinates, dy = 150 / 110540, dx = 150 / (111320 * Math.cos((y * Math.PI) / 180));
    ring = [[y - dy, x - dx], [y - dy, x + dx], [y + dy, x + dx], [y + dy, x - dx]];
  }
  if (!ring || ring.length < 3 || areaKm2(ring) > MAX_KM2) return null;
  return ring.map(([a, b]) => [Math.round(a * 1e6) / 1e6, Math.round(b * 1e6) / 1e6]);
}
function band(line, m) {
  if (line.length < 2) return null;
  const kx = 111320 * Math.cos((line[0][0] * Math.PI) / 180), ky = 110540, left = [], right = [];
  for (let i = 0; i < line.length; i++) {
    const a = line[Math.max(0, i - 1)], b = line[Math.min(line.length - 1, i + 1)];
    const dx = (b[1] - a[1]) * kx, dy = (b[0] - a[0]) * ky, len = Math.hypot(dx, dy) || 1, nx = -dy / len, ny = dx / len;
    left.push([line[i][0] + (ny * m) / ky, line[i][1] + (nx * m) / kx]);
    right.push([line[i][0] - (ny * m) / ky, line[i][1] - (nx * m) / kx]);
  }
  return [...left, ...right.reverse()];
}

// ---------- Google Search step ----------
// Step 1, with Google Search on: a plain question. (Asked for JSON directly, the model usually answers from
// memory without searching; asked in plain words it searches every time.)
export function searchQuestion(city, country, today = "") {
  return `What do news and police reports from the last 12 months${today ? ` (today is ${today})` : ""} say about which specific streets, squares, stations, parks, beaches or small neighbourhoods in ${city}, ${country} are dangerous for someone walking, especially at night? Search the web in English and in the main local language of ${city}. Name each place, what was reported there, and its name in the local script if it has one.`;
}
// Step 2, no search: the report from step 1 -> a list.
export function listPrompt(city, country, report) {
  return `Below is a report about places in ${city}, ${country} that news and police reports describe as dangerous. List the SPECIFIC places it names: a street, a square, a station or bus stand area, a park, a beach, or a named neighbourhood. Not the whole city and not large districts.
Use ONLY this report; add nothing. Skip any place the report describes by who lives there (religion, ethnicity, caste, migrants, poverty) rather than by a reported problem.
For each place give: its name in English exactly as the report writes it, a search string that finds it on OpenStreetMap (the local name in the local script if the report gives one), what is reported there in one short plain sentence, and the hours it applies (0-23; 21 to 5 if the report only says "at night"; 0 to 24 if always).
Return ONLY JSON, at most ${MAX_AREAS} places, or {"areas":[]}:
{"areas":[{"name":"","place":"","why":"","fromHour":21,"toHour":5}]}

REPORT
${String(report).slice(0, 12000)}`;
}

const siteOf = (c) => str(c?.web?.title, 60).toLowerCase().replace(/^www\./, "");
// The list from step 2, with what Google Search returned in step 1: the pages (groundingChunks: [{web: {uri, title}}])
// and which sentences of the report each page backs (groundingSupports: [{segment: {text}, groundingChunkIndices}]).
// An area is kept only when a sentence that names it is backed by a page; its sources are those pages (type
// "search"). [] unless at least two different sites stand behind the report.
export function readSearched(text, chunks, supports) {
  const pages = (Array.isArray(chunks) ? chunks : []).map((c) => { const site = siteOf(c), url = str(c?.web?.uri, 600); return site && /^https:\/\//.test(url) ? { url, site, type: "search" } : null; });
  if (new Set(pages.filter(Boolean).map((p) => p.site)).size < 2) return [];
  const backed = (Array.isArray(supports) ? supports : []).map((s) => ({ text: ` ${norm(s?.segment?.text)} `, pages: (s?.groundingChunkIndices || []).map((i) => pages[i]).filter(Boolean) })).filter((s) => s.pages.length);
  const t = String(text || ""), a = t.indexOf("{"), b = t.lastIndexOf("}");
  let list; try { list = JSON.parse(t.slice(a, b + 1)).areas; } catch { return []; }
  if (!Array.isArray(list)) return [];
  const out = [], seen = new Set();
  for (const x of list) {
    const name = str(x?.name, 80), place = str(x?.place, 120) || name, why = str(x?.why, 200), id = slug(name);
    if (!name || !why || !id || seen.has(id) || IDENTITY.test(`${name} ${why}`)) continue;
    // A name that is only generic words ("the station", "city centre") names no place.
    const words = norm(name).split(" ").filter((w) => w.length >= 4 && !GENERIC.has(w));
    if (!words.length) continue;
    const sites = new Map();
    for (const s of backed) if (words.every((w) => s.text.includes(` ${w} `))) for (const pg of s.pages) if (!sites.has(pg.site)) sites.set(pg.site, pg);
    if (!sites.size) continue; // no page backs a sentence that names it
    seen.add(id);
    out.push({ id, name, place, why, fromHour: hour(x.fromHour, 21), toHour: hour(x.toHour, 5), sources: [...sites.values()].slice(0, 3), official: false });
    if (out.length === MAX_AREAS) break;
  }
  return out;
}

// Free-source areas first; a searched area is added only when its name isn't already there.
export function mergeAreas(checked, searched) {
  const ids = new Set(checked.map((a) => a.id));
  return [...checked, ...searched.filter((a) => !ids.has(a.id))].slice(0, MAX_AREAS);
}
