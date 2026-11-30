// First launch: Figma "Onboarding v3". Each screen shows Beacon solving a problem, then asks for one thing.
// Order and skip rules: js/onboarding.js. Pictures: live/img/ (exported from Figma). Text and buttons are HTML.
import { store, cleanPhone, shortPhone, joinNames } from "../../js/store.js";
import { nextStep, skipTo } from "../../js/onboarding.js";
import { checkinLink } from "./answering.js";
import { bookingScreen } from "./bookingscreen.js";

const esc = (t) => String(t ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const TINTS = [["var(--blue-tint)", "var(--blue)"], ["var(--amber-tint)", "var(--amber)"], ["var(--green-tint)", "var(--green)"]];

// ctx: { city: () => ({name, country}), numbers: () => ({police, ambulance}), counts: () => ({hospitals, police, pharmacies, scams, researching}),
//        onPosition(pos), done() }
export function onboarding(app, ctx) {
  const $ = (s) => app.querySelector(s);
  let step = "night", note = "", readyTimer = null, adding = false;
  const go = (s) => { step = s; note = ""; draw(); window.scrollTo(0, 0); };
  const next = () => { const n = nextStep(step, { contacts: store.contacts.length }); n === null ? ctx.done() : go(n); };
  const top = (left = "") => `<div class="onb-top"><span class="small">${left}</span><button class="link small" id="skip" style="color:var(--muted)">Skip</button></div>`;
  const bubble = (t) => `<div class="bubble you" style="align-self:flex-end">${t}</div>`;
  const card = (title, detail, tint, color, glyph) => `<div class="card"><div class="tile" style="background:${tint};color:${color};width:36px;height:36px;border-radius:12px">${glyph}</div><div><div class="label">${title}</div><p class="small">${detail}</p></div></div>`;

  const peopleForm = () => `<input class="field" id="me" placeholder="Your first name" value="${esc(store.name)}" autocomplete="given-name" aria-label="Your first name">
      ${store.contacts.map((c, i) => { const [t, col] = TINTS[i % 3]; return `<div class="card"><div class="tile" style="background:${t};color:${col};font-weight:600">${esc(c.name[0]?.toUpperCase())}</div><div class="grow"><div class="label">${esc(c.name)}</div><p class="small">${esc(shortPhone(c.phone))}</p></div><button class="link small" data-del="${i}">Remove</button></div>`; }).join("")}
      ${"contacts" in navigator && "select" in navigator.contacts ? '<button class="btn quiet" id="pick">Choose from contacts</button>' : ""}
      <input class="field" id="cname" placeholder="Their name, e.g. Mom"><input class="field" id="cphone" placeholder="Phone with country code, e.g. +972…" inputmode="tel">
      <button class="link left" id="add">+ Add person</button><p class="error">${esc(note)}</p>
      ${store.contacts.length ? familyCard() : ""}
      <div class="grow"></div>
      <button class="btn" id="go" ${store.contacts.length ? "" : "disabled"}>Continue</button>`;

  // Once someone is added: the link that puts "Beacon Family" on their phone. It is how they get her SOS and
  // alerts (a web app they add to their Home Screen; no store download). Made once, online (answering.js).
  let familyLink = null;
  const linkLine = () => (familyLink ? esc(familyLink.replace(/^https?:\/\//, "").replace(/#.*/, "")) : navigator.onLine ? "Making their link…" : "Beacon needs a connection once to make the link.");
  const familyCard = () => `<div class="card col" id="family"><div class="label">Send ${esc(joinNames(store.contacts.map((c) => c.name)))} the Beacon Family app</div>
        <p class="small">It's how your SOS reaches their phone. They open the link, add it to their Home Screen and turn on alerts.</p>
        <p class="small" id="famlink" style="word-break:break-all;color:var(--muted)">${linkLine()}</p>
        <button class="btn quiet" id="link">Text them the link</button>
        <button class="link" id="copy">Copy the link</button></div>`;
  const makeFamilyLink = async () => {
    if (!familyLink) familyLink = await checkinLink(ctx.city()).catch(() => null);
    if ($("#famlink")) $("#famlink").textContent = familyLink ? familyLink.replace(/^https?:\/\//, "").replace(/#.*/, "") : "Beacon needs a connection once to make the link.";
    return familyLink;
  };
  const familyText = (link) => `${store.name || "I"} added you to Beacon. Open this link to get the Beacon Family app: add it to your Home Screen and tap "Get alerts on this phone". Then ${store.name ? `${store.name}'s` : "my"} SOS reaches your phone, and you can see how ${store.name || "I"} ${store.name ? "is" : "am"} any time: ${link}`;

  const screens = {
    night: () => `${top("Lapa, Rio de Janeiro · 1:40 a.m.")}
      <img class="onb-img" src="img/onb-rio.png" alt="Map: his map's route goes through a dangerous area; Beacon's route goes around it">
      <div class="onb-pad stack"><h2 class="onb-story">An American tourist was walking back from a bar in Rio at night. His map took the quickest way, into a dangerous area, and never warned him. Beacon shows you the areas to avoid and walks you around them.</h2>
      <button class="btn" id="allow">Allow location</button><p class="error">${esc(note)}</p></div>`,

    nosignal: () => { const n = ctx.numbers(); return `${top("Far from a hospital, no signal")}<div class="onb-pad stack">
      <span class="chip" style="align-self:flex-start">✈ Airplane mode · no signal</span>${bubble("I feel very sick. Where do I go?")}
      <div class="card col"><h2>Call ${esc(n.ambulance)} for an ambulance now</h2><p>The nearest hospital is 3 h 40 by car. The route is saved on your phone. A pharmacy 4 min away is open until 11 p.m.</p>
        <img class="onb-img" style="border-radius:14px" src="img/onb-nosignal.png" alt="The saved route to the hospital"><span class="badge">On this phone · no internet used</span></div>
      <div class="grow"></div><span class="btn red onb-demo" aria-hidden="true">Call ambulance ${esc(n.ambulance)}</span><button class="btn quiet" id="go">Next</button></div>`; },

    people: () => `${top()}<div class="onb-pad stack"><h1>Add people who can check on you</h1>
      ${card("They can ask how you are, any time", "Even when you have no connection or can't answer. Beacon replies for you with where you are and where you came from.", "var(--blue-tint)", "var(--blue)", "?")}
      ${card("If something's off, they hear first", "Stopped too long on your way back, or an SOS: Beacon messages them by itself.", "var(--amber-tint)", "var(--amber)", "!")}
      ${card("Only they can read it", "Locked for them. Nothing readable is kept on Beacon's servers.", "var(--green-tint)", "var(--green)", "✓")}
      ${adding || store.contacts.length ? peopleForm() : `<div class="bubble beacon" style="align-self:flex-start;padding:8px 14px">Mom: All OK? 🙂</div>
      <div class="card col onb-answer"><span class="small" style="color:var(--blue)">Beacon, for Julia</span><p>Julia is walking back on the main road, 6 min from her hotel. She left the bar at 23:20.</p>
        <p class="small">📍 Av. Mem de Sá, Rio de Janeiro · -22.9133, -43.1816 <span class="link">Open map</span></p><p class="small" style="color:var(--green)">✓ Not in a dangerous area</p></div>
      <div class="grow"></div><button class="btn" id="addpeople">Add trusted people</button>`}</div>`,

    danger: () => { const n = ctx.numbers(); return `${top("What Mom gets, without asking")}<div class="onb-pad stack">
      <div class="card col"><span class="small"><i class="dot" style="background:var(--red)"></i> Beacon, for Julia · now</span><h2>Julia just walked into a dangerous area</h2>
        <p class="small">Official reports name this area as dangerous at night. She hasn't pressed SOS. Beacon told her too.</p>
        <img class="onb-img" style="border-radius:14px" src="img/onb-danger.png" alt="Map: Julia inside an area marked dangerous">
        <p class="small">📍 2 min from her hotel <span class="link">Open map</span></p>
        <div class="onb-two"><span class="btn onb-demo" aria-hidden="true">Call Julia</span><span class="btn red onb-demo" aria-hidden="true">Police ${esc(n.police)}</span></div></div>
      <p class="small">What Julia sees on her phone</p>
      <div class="card col"><div class="row" style="gap:10px;align-items:flex-start;flex-wrap:nowrap"><div class="tile" style="background:var(--red-tint);color:var(--red);width:22px;height:22px;border-radius:7px;font-size:13px">!</div>
        <div><div class="label">You're in a dangerous area</div><p class="small">Mom, Dad and Alwis were told. The busy road is 2 min to your left.</p></div></div>
        <div class="onb-two"><span class="btn quiet onb-demo" aria-hidden="true">✓ I'm OK, tell them</span><span class="btn red onb-demo" aria-hidden="true">Hold for SOS</span></div></div>
      <div class="grow"></div><button class="btn" id="go">Next</button></div>`; },

    sos: () => { const n = ctx.numbers(); return `${top("If something happens")}<div class="onb-pad stack">
      <span class="btn red onb-demo" aria-hidden="true">Hold for SOS · works with no signal</span>
      <div class="label" style="color:var(--green)">✓ Mom, Dad and Alwis got everything</div>
      <div class="card col"><p class="label">Julia needs help: being followed near her hotel. 23:58.</p>
        <p class="small">Live map of where she is · her route from the last hour · her hotel · Call Julia, or police ${esc(n.police)}.</p></div>
      <p class="small">Call with one tap</p>
      <div class="onb-call red"><span>Police ${esc(n.police)}</span><span>Call</span></div>
      <div class="onb-call"><span>Ambulance ${esc(n.ambulance)}</span><span class="link">Call</span></div>
      <div class="grow"></div><button class="btn" id="go">Next</button></div>`; },

    late: () => `${top("Walking back late at night")}
      <div class="onb-scan"><img class="onb-img" src="img/onb-late.png" alt="Map: police, a 24-hour pharmacy and the hotel ringed in yellow">
        <div class="card onb-banner"><i class="dot" style="background:var(--yellow)"></i><span class="label">It's 23:40. Safe places near you are lit up.</span></div></div>
      <div class="onb-pad stack"><div class="card col onb-list">
        <p><i class="dot" style="background:var(--yellow)"></i><b>Police station</b> <span class="small">3 min walk · open 24 h</span></p>
        <p><i class="dot" style="background:var(--yellow)"></i><b>City Pharmacy</b> <span class="small">4 min · open 24 h</span></p>
        <p><i class="dot" style="background:var(--yellow)"></i><b>Your hotel</b> <span class="small">6 min · open all night</span></p></div>
      <div class="grow"></div><button class="btn" id="go">Next</button></div>`,

    scan: () => `${top("Taking out cash at night")}<div class="onb-pad stack">
      <div class="bubble you onb-photo" style="align-self:flex-end"><img src="img/onb-atm.jpg" alt="A street ATM with a bulky card reader fitted over the slot"><span>Is this legit?</span></div>
      <div class="card col"><h2>It's a scam. Don't use this ATM.</h2><p>There's a skimmer on the card slot: a fake reader that copies your card, while a hidden camera films your PIN. Travelers report these on street ATMs in Rio de Janeiro.</p>
        <p class="small" style="background:var(--amber-tint);padding:10px 12px;border-radius:12px;color:var(--ink)">Cancel, take your card and walk away. Use an ATM inside a bank, and cover the keypad when you type your PIN.</p>
        <span class="badge" style="color:var(--blue)">Reported by travelers in Rio de Janeiro · 6 sources</span></div>
      <div class="grow"></div><button class="btn" id="allow">Allow camera</button><p class="error">${esc(note)}</p></div>`,

    ready: () => {
      const c = ctx.city(), n = ctx.counts(), name = c.name || "your city";
      const row = (title, detail, done, [tint, color, glyph]) => `<div class="card"><div class="tile" style="background:${tint};color:${color};width:36px;height:36px;border-radius:12px">${glyph}</div><div class="grow"><div class="label">${title}</div><p class="small">${detail}</p></div><span class="stamp" style="color:${done ? "var(--green)" : "var(--muted)"}">${done ? "Done" : "…"}</span></div>`;
      // "0 hospitals" reads like a bug: say plainly that none was found.
      const count = (k, one, many, none) => (k ? `${k} ${k === 1 ? one : many}` : n.placesDone ? none : many[0].toUpperCase() + many.slice(1));
      return `<div class="onb-pad stack" style="padding-top:56px"><h1>Getting ${esc(name)} ready</h1>
        ${!c.name ? '<p class="small">Turn on location so Beacon knows which city you\'re in. You can start now; it fills in by itself.</p>' : ""}
        ${row(count(n.hospitals, "hospital", "hospitals", "No hospital found nearby"), n.nearestHospital ? `Nearest: ${esc(n.nearestHospital)}` : "Near you, open 24 hours", n.placesDone, ["var(--red-tint)", "var(--red)", "+"])}
        ${row(count(n.police, "police station", "police stations", "No police station found nearby"), "Near you", n.placesDone, ["var(--blue-tint)", "var(--blue)", "◆"])}
        ${row(count(n.pharmacies, "24-hour pharmacy", "24-hour pharmacies", "No 24-hour pharmacy nearby"), n.placesDone && !n.pharmacies ? "Hospitals are saved instead" : "Near you", n.placesDone, ["var(--green-tint)", "var(--green)", "✚"])}
        ${row(n.scams ? `${n.scams} ${n.scams === 1 ? "scam" : "scams"} travelers report` : "Scams travelers report", n.researching ? "Looking up reports…" : n.scams ? "Checked when you scan a photo" : "None saved yet. Beacon looks again when you're online.", !n.researching && n.scams > 0, ["var(--amber-tint)", "var(--amber)", "!"])}
        ${row(n.areasResearching ? "Areas to avoid at night" : `${n.areas} ${n.areas === 1 ? "area" : "areas"} to avoid at night`, n.areasResearching ? "Reading travel advice, news and travelers' reports…" : n.areas ? "From travel advice and Beacon's list. Your routes go around them." : "None found in travel advice yet", !n.areasResearching, ["var(--red-tint)", "var(--red)", "◐"])}
        <p class="small">Saved on your phone, so it all works with no signal.</p>
        <div class="grow"></div><button class="btn" id="go">Start exploring${c.name ? ` ${esc(c.name)}` : ""}</button></div>`;
    },
  };

  function draw() {
    if (step === "trip") return bookingScreen(app, { skip: next, back: next }); // "Traveling somewhere new?"
    app.innerHTML = `<div class="onb">${screens[step]()}</div>`;
    $("#skip")?.addEventListener("click", () => go(skipTo(step)));
    $("#go")?.addEventListener("click", () => {
      if (step === "people") savePeople();
      next();
    });
    wire[step]?.();
  }

  const savePeople = () => { store.name = $("#me")?.value || store.name; };
  const wire = {
    night: () => $("#allow").addEventListener("click", () => { // the story and the location ask on one screen
      if (!navigator.geolocation) return next();
      navigator.geolocation.getCurrentPosition((pos) => { ctx.onPosition(pos); next(); }, () => { note = "Location is off. You can turn it on later in your browser's settings."; draw(); setTimeout(() => step === "night" && next(), 1800); }, { enableHighAccuracy: true, timeout: 15000 });
    }),
    people: () => {
      $("#addpeople")?.addEventListener("click", () => { adding = true; draw(); $("#me")?.focus(); });
      if (!$("#cname")) return;
      const add = () => {
        const name = $("#cname").value.trim(), phone = cleanPhone($("#cphone").value);
        if (!name && !$("#cphone").value.trim()) return true;
        if (!name || !phone) { note = "Add a name and a phone number that starts with + and the country code."; draw(); return false; }
        savePeople(); store.addContact(name, phone); return true;
      };
      $("#add").addEventListener("click", () => { if (add()) draw(); });
      app.querySelectorAll("[data-del]").forEach((b) => b.addEventListener("click", () => { store.removeContact(+b.dataset.del); draw(); }));
      $("#pick")?.addEventListener("click", async () => {
        try { for (const c of await navigator.contacts.select(["name", "tel"], { multiple: true })) { const p = (c.tel || []).map(cleanPhone).find(Boolean); if (p) store.addContact((c.name || [])[0] || p, p); } } catch { /* closed */ }
        draw();
      });
      $("#link")?.addEventListener("click", async () => {
        savePeople();
        const link = await makeFamilyLink();
        if (link) location.href = `sms:${store.contacts.map((c) => c.phone).join(",")}?&body=${encodeURIComponent(familyText(link))}`;
      });
      $("#copy")?.addEventListener("click", async () => {
        savePeople();
        const link = await makeFamilyLink();
        if (!link) return;
        try { await navigator.clipboard.writeText(familyText(link)); $("#copy").textContent = "Copied. Paste it in a message to them."; } catch { $("#famlink").textContent = link; }
      });
      if (store.contacts.length) makeFamilyLink(); // shows the link under the card as soon as it exists
      // "Continue" with names typed but not added yet: add them first.
      $("#go").addEventListener("click", (e) => { if (!add()) e.stopImmediatePropagation(); }, { capture: true });
      $("#cphone").addEventListener("input", () => { if ($("#cname").value.trim() && cleanPhone($("#cphone").value)) $("#go").disabled = false; });
    },
    scan: () => $("#allow").addEventListener("click", async () => {
      try { const s = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment" } }); s.getTracks().forEach((t) => t.stop()); next(); }
      catch { note = "Camera is off. You can still pick a photo from your gallery when you scan."; draw(); setTimeout(() => step === "scan" && next(), 1800); }
    }),
    // One timer for the whole screen (draw() runs wire.ready again on every tick).
    ready: () => { readyTimer ??= setInterval(() => { if (step !== "ready" || !app.querySelector(".onb")) { clearInterval(readyTimer); readyTimer = null; return; } draw(); }, 2000); },
  };

  draw();
}
