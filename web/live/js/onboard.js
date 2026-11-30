// First launch, every screen in one look (Figma "Beacon onboarding (new look)"): a soft tint, flat shapes, a
// picture on top, a bold headline, and one thing asked at a time.
//   intro   four screens she swipes through (intro.js); the first asks for her location
//   people  her name, then who should hear from her, then their number: one question per screen
//   trip    "Where are you staying?"
//   ready   "Getting <city> ready"
// Order and skip rules: js/onboarding.js.
import { store, cleanPhone, shortPhone, joinNames } from "../../js/store.js";
import { nextStep, skipTo } from "../../js/onboarding.js";
import { checkinLink } from "./answering.js";
import { bookingScreen } from "./bookingscreen.js";
import { intro } from "./intro.js";
import { gmailAvailable } from "./gmail.js";
import { suggestUnder } from "./suggest.js";
import { withDetails, redrawBox } from "../../js/details.js";

const esc = (t) => String(t ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const TINTS = [["var(--blue-tint)", "var(--blue)"], ["var(--amber-tint)", "var(--amber)"], ["var(--green-tint)", "var(--green)"]];
const SHAPES = '<i class="intro-shape tri"></i><i class="intro-shape arc"></i><i class="intro-shape blob"></i><i class="intro-dot a"></i><i class="intro-dot b"></i><i class="intro-dot c"></i>';
// One picture screen: the tint, the shapes, the picture, then whatever the screen asks.
const page = (cls, tint, shape, art, alt, body) => `<div class="intro stay ${cls}" style="background:${tint}"><section class="intro-page on" style="--shape:${shape}">
  <div class="intro-art" role="img" aria-label="${alt}">${SHAPES}<img class="intro-layer" id="art" src="img/intro/${art}.webp" alt="" draggable="false"></div>${body}</section></div>`;

// ctx: { city: () => ({name, country}), numbers: () => ({police, ambulance}), counts: () => ({hospitals, police, pharmacies, scams, researching}),
//        near: () => {lat, lng} | null, onPosition(pos), done() }
export function onboarding(app, ctx) {
  const $ = (s) => app.querySelector(s);
  let step = "intro", readyTimer = null;
  const go = (s) => { step = s; draw(); window.scrollTo(0, 0); };
  const next = () => { const n = nextStep(step, { contacts: store.contacts.length }); n === null ? ctx.done() : go(n); };

  // ---------- Her people: one question at a time ----------
  // q: "me" (her first name) -> "who" (their name) -> "phone" (their number) -> "list" (who is added, the family link).
  let q = null, their = "", note = "", cheer = false;
  // Once someone is added: the link that puts "Beacon Family" on their phone. It is how they get her SOS and
  // alerts (a web app they add to their Home Screen; no store download). Made once, online (answering.js).
  let familyLink = null;
  const makeFamilyLink = async () => {
    if (!familyLink) familyLink = await checkinLink(ctx.city()).catch(() => null);
    if ($("#famlink")) $("#famlink").textContent = familyLink ? "" : "Beacon needs a connection once to make the link.";
    return familyLink;
  };
  const familyText = (link) => `${store.name || "I"} added you to Beacon. Open this link to get the Beacon Family app: add it to your Home Screen and tap "Get alerts on this phone". Then ${store.name ? `${store.name}'s` : "my"} SOS reaches your phone, and you can see how ${store.name || "I"} ${store.name ? "is" : "am"} any time: ${link}`;

  function people() {
    q ??= !store.name ? "me" : store.contacts.length ? "list" : "who";
    const picker = "contacts" in navigator && "select" in navigator.contacts;
    const asks = {
      me: { h: "First, what's<br>your name?", p: "Your people see it in the messages Beacon sends them.", btn: "Next",
        field: `<input class="field" id="f" placeholder="Your first name" value="${esc(store.name)}" autocomplete="given-name" aria-label="Your first name">` },
      who: { h: "Who should<br>hear from you?", p: "Someone who would want to know you're OK. You can add more people after.", btn: "Next", back: "me",
        field: `<input class="field" id="f" placeholder="Their name, e.g. Mom" value="${esc(their)}" autocomplete="off" aria-label="Their name">` },
      phone: { h: `What's ${esc(their)}'s<br>number?`, p: "So you can call them from Beacon. SOS alerts go to their Beacon Family app.", btn: `Add ${esc(their)}`, back: "who",
        field: '<input class="field" id="f" placeholder="Phone with country code, e.g. +972…" inputmode="tel" autocomplete="off" aria-label="Their phone number">' },
    };
    const a = asks[q];
    const body = a
      ? `<div class="intro-text ask"><h1>${a.h}</h1></div>
         <div class="stay-choices ask"><form id="ask">${a.field}<p class="error" role="status">${esc(note)}</p><button class="btn">${a.btn}</button></form>
           ${q === "who" && picker ? '<button class="btn quiet" id="pick">Choose from contacts</button>' : ""}
           ${a.back ? '<button class="link" id="back">Back</button>' : ""}</div>`
      : `<div class="intro-text ask"><h1>Your people</h1></div>
         <div class="stay-choices">
           ${store.contacts.map((c, i) => { const [t, col] = TINTS[i % 3]; return `<div class="card"><div class="tile" style="background:${t};color:${col};font-weight:600">${esc(c.name[0]?.toUpperCase())}</div><div class="grow"><div class="label">${esc(c.name)}</div><p class="small">${esc(shortPhone(c.phone))}</p></div><button class="link small" data-del="${i}">Remove</button></div>`; }).join("")}
           <div class="card col" id="family"><div class="label">Send ${esc(joinNames(store.contacts.map((c) => c.name)))} the Beacon Family app</div>
             <p class="small">Anyone with your link can see your last saved place. It updates while Beacon is open.</p>
             <button class="btn quiet" id="copy">Copy the link</button>
             <p class="small" id="famlink" role="status" style="word-break:break-all;color:var(--muted)">${familyLink || navigator.onLine ? "" : "Beacon needs a connection once to make the link."}</p></div>
           <button class="btn" id="go">Continue</button><button class="btn quiet" id="more">Add another person</button></div>`;
    app.innerHTML = page(`people${cheer ? " cheer" : ""}`, "#E4F4EC", "#BFE6D2", "6-family", "The traveler in a hug with her mother and father, a dog beside them.", body);
    cheer = false; note = "";

    const to = (nextQ) => { q = nextQ; people(); };
    $("#back")?.addEventListener("click", () => to(a.back));
    $("#f")?.focus({ preventScroll: true });
    $("#ask")?.addEventListener("submit", (e) => {
      e.preventDefault();
      const v = $("#f").value.trim();
      if (q === "me") { if (!v) { note = "Type your first name."; return people(); } store.name = v; return to(store.contacts.length ? "list" : "who"); }
      if (q === "who") { if (!v) { note = "Type their name, like Mom."; return people(); } their = v; return to("phone"); }
      const phone = cleanPhone(v);
      if (!phone) { note = "Type the number with + and the country code, like +1 212 555 0100."; return people(); }
      store.addContact(their, phone); their = ""; cheer = true; to("list"); // the picture gives a small bounce for each person added
    });
    $("#pick")?.addEventListener("click", async () => {
      try { for (const c of await navigator.contacts.select(["name", "tel"], { multiple: true })) { const p = (c.tel || []).map(cleanPhone).find(Boolean); if (p) store.addContact((c.name || [])[0] || p, p); } } catch { /* closed */ }
      if (store.contacts.length) { cheer = true; to("list"); }
    });
    if (q !== "list") return;
    if (!store.contacts.length) return to("who"); // the last one was removed
    app.querySelectorAll("[data-del]").forEach((b) => b.addEventListener("click", () => { store.removeContact(+b.dataset.del); people(); }));
    $("#more").onclick = () => to("who");
    $("#go").onclick = next;
    $("#copy").onclick = async () => {
      const link = await makeFamilyLink();
      if (!link) return;
      try { await navigator.clipboard.writeText(familyText(link)); $("#copy").textContent = "Copied. Paste it in a message to them."; } catch { $("#famlink").textContent = link; }
    };
    makeFamilyLink(); // made now, so Copy works at once; says so under the button when it can't be
  }

  // ---------- "Where are you staying?": her home or her hotel, typed in, or found in her booking emails ----------
  // Either way the check itself (map, hospitals, the drive) runs on the booking screen, then onboarding goes on.
  let typing = false;
  function stay() {
    app.innerHTML = page("", "#E7EEFF", "#C9D8FF", "5-stay", "The traveler arrives with a suitcase at a small hotel next to a house, under a map pin with a home on it.",
      `<div class="intro-text"><h1>Where are<br>you staying?</h1></div>
      <div class="stay-choices">${typing
        ? `<form id="addr"><input class="field" id="address" placeholder="Street and number, city, country" autocomplete="street-address" aria-label="Your address"><div id="found"></div><button class="btn">Save this address</button></form><button class="link" id="other">Use my email instead</button>`
        : `<div id="mailbox"><button class="btn" id="mail">Find my hotel in my email</button></div><p class="small" id="mailnote">Beacon looks only for hotel bookings, and reads them on this device.</p><button class="btn quiet" id="type">Type my address</button>`}
        <button class="link" id="skipstay">Skip</button></div>`);
    $("#skipstay").onclick = next;
    const open = (start) => bookingScreen(app, { skip: next, back: next, start });
    $("#type")?.addEventListener("click", () => { typing = true; stay(); $("#address").focus(); });
    $("#other")?.addEventListener("click", () => { typing = false; stay(); });
    $("#addr")?.addEventListener("submit", (e) => { e.preventDefault(); const a = $("#address").value.trim(); if (a) open({ address: a }); });
    if ($("#address")) suggestUnder($("#address"), $("#found"), () => ctx.near?.() ?? null, (x) => open({ address: [x.name, x.where].filter(Boolean).join(", "), picked: x }));
    const useMail = () => $("#mail")?.addEventListener("click", async () => open((await gmailAvailable()) ? { gmail: true } : null));
    useMail();
    // Without Gmail set up on this site she can still paste a booking: say so on the button, and how beside it.
    // What happens to her email always shows.
    gmailAvailable().then((ok) => {
      if (ok || !$("#mailbox")) return;
      $("#mailbox").innerHTML = withDetails({ id: "d-booking", about: "adding a booking", row: '<button class="btn" id="mail">Add my hotel booking</button>', details: '<p class="small">Paste the confirmation email.</p>' });
      $("#mailnote").textContent = "Beacon reads it on this device.";
      useMail();
    });
  }

  // ---------- "Getting <city> ready": what Beacon has saved for where she is, filling in as it arrives ----------
  function ready() {
    const c = ctx.city(), n = ctx.counts(), name = c.name || "your city";
    // about: a description that opens when she taps the row. What was found, or not found, always shows (detail).
    const row = (title, detail, done, [tint, color, glyph], about = "") => `<div class="ready-row">${withDetails({ id: "d-areas", about: "the areas to avoid", tapRow: true, details: about && `<p class="small">${about}</p>`,
      row: `<span class="tile" style="background:${tint};color:${color}">${glyph}</span><span class="grow"><span class="label">${title}</span>${detail ? `<span class="small">${detail}</span>` : ""}</span><span class="ready-mark ${done ? "done" : ""}" role="img" aria-label="${done ? "Done" : "Working on it"}"></span>` })}</div>`;
    // "0 hospitals" reads like a bug: say plainly that none was found.
    const count = (k, one, many, none) => (k ? `${k} ${k === 1 ? one : many}` : n.placesDone ? none : many[0].toUpperCase() + many.slice(1));
    const rows = `${row(count(n.hospitals, "hospital", "hospitals", "No hospital found nearby"), n.nearestHospital ? `Nearest: ${esc(n.nearestHospital)}` : "", n.placesDone, ["var(--red-tint)", "var(--red)", "+"])}
      ${row(count(n.police, "police station", "police stations", "No police station found nearby"), "", n.placesDone, ["var(--blue-tint)", "var(--blue)", "◆"])}
      ${row(count(n.pharmacies, "24-hour pharmacy", "24-hour pharmacies", "No 24-hour pharmacy nearby"), n.placesDone && !n.pharmacies ? "Hospitals are saved instead" : "", n.placesDone, ["var(--green-tint)", "var(--green)", "✚"])}
      ${row(n.areasResearching ? "Areas to avoid at night" : `${n.areas} ${n.areas === 1 ? "area" : "areas"} to avoid at night`, n.areasResearching ? "Reading travel advice and reports…" : n.areas ? "" : "None found in travel advice yet", !n.areasResearching, ["var(--red-tint)", "var(--red)", "◐"], !n.areasResearching && n.areas ? "Your routes go around them." : "")}`;
    // Redrawn every 2 seconds while things arrive: only the parts that change, so the picture stays still.
    if ($(".intro.ready")) { redrawBox($("#rows"), rows); $("#readyh").innerHTML = `Getting<br>${esc(name)} ready`; $("#go").textContent = `Start exploring${c.name ? ` ${c.name}` : ""}`; return; }
    app.innerHTML = page("ready", "#FFEBDA", "#FFD5AE", "7-city", "The traveler walks down a street with a hospital, a police station and a home, and a signpost pointing to each.",
      `<div class="intro-text"><h1 id="readyh">Getting<br>${esc(name)} ready</h1>
        ${c.name ? "" : "<p>Turn on location so Beacon knows which city you're in.</p>"}</div>
      <div class="stay-choices"><div class="ready-rows" id="rows" aria-live="polite">${rows}</div>
        <button class="btn" id="go">Start exploring${c.name ? ` ${esc(c.name)}` : ""}</button></div>`);
    $("#go").onclick = next;
    readyTimer ??= setInterval(() => { if (step !== "ready" || !$(".intro.ready")) { clearInterval(readyTimer); readyTimer = null; return; } ready(); }, 2000);
  }

  // Asks the browser for her location. Resolves to "" when it is given, or to a short note when it is not.
  const allowLocation = () => new Promise((ok) => {
    if (!navigator.geolocation) return ok("");
    navigator.geolocation.getCurrentPosition((pos) => { ctx.onPosition(pos); ok(""); }, () => ok("Location is off. You can turn it on later in your browser's settings."), { enableHighAccuracy: true, timeout: 15000 });
  });

  function draw() {
    // The intro asks for her location on its first screen, and its last screen leads straight into adding people.
    if (step === "intro") return intro(app, { done: next, skip: () => go(skipTo(step)), allowLocation });
    if (step === "people") return people();
    if (step === "trip") return stay();
    return ready();
  }

  draw();
}
