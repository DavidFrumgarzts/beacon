// First launch. It opens with the picture intro (intro.js), then asks for one thing per screen.
// Order and skip rules: js/onboarding.js. Text and buttons are HTML.
import { store, cleanPhone, shortPhone, joinNames } from "../../js/store.js";
import { nextStep, skipTo } from "../../js/onboarding.js";
import { checkinLink } from "./answering.js";
import { bookingScreen } from "./bookingscreen.js";
import { intro } from "./intro.js";
import { gmailAvailable } from "./gmail.js";

const esc = (t) => String(t ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const TINTS = [["var(--blue-tint)", "var(--blue)"], ["var(--amber-tint)", "var(--amber)"], ["var(--green-tint)", "var(--green)"]];

// ctx: { city: () => ({name, country}), numbers: () => ({police, ambulance}), counts: () => ({hospitals, police, pharmacies, scams, researching}),
//        onPosition(pos), done() }
export function onboarding(app, ctx) {
  const $ = (s) => app.querySelector(s);
  let step = "intro", note = "", readyTimer = null, adding = false;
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
    people: () => `${top()}<div class="onb-pad stack"><h1>Add people who can check on you</h1>
      ${card("They can ask how you are, any time", "Even when you have no connection or can't answer. Beacon replies for you with where you are and where you came from.", "var(--blue-tint)", "var(--blue)", "?")}
      ${card("If something's off, they hear first", "Stopped too long on your way back, or an SOS: Beacon messages them by itself.", "var(--amber-tint)", "var(--amber)", "!")}
      ${card("Only they can read it", "Locked for them. Nothing readable is kept on Beacon's servers.", "var(--green-tint)", "var(--green)", "✓")}
      ${adding || store.contacts.length ? peopleForm() : `<div class="bubble beacon" style="align-self:flex-start;padding:8px 14px">Mom: All OK? 🙂</div>
      <div class="card col onb-answer"><span class="small" style="color:var(--blue)">Beacon, for Julia</span><p>Julia is walking back on the main road, 6 min from her hotel. She left the bar at 23:20.</p>
        <p class="small">📍 Av. Mem de Sá, Rio de Janeiro · -22.9133, -43.1816 <span class="link">Open map</span></p><p class="small" style="color:var(--green)">✓ Not in a dangerous area</p></div>
      <div class="grow"></div><button class="btn" id="addpeople">Add trusted people</button>`}</div>`,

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

  // "Where are you staying?" (Figma "05"): her home or her hotel, typed in, or found in her booking emails.
  // Either way the check itself (map, hospitals, the drive) runs on the booking screen, then onboarding goes on.
  let typing = false;
  function stay() {
    app.innerHTML = `<div class="intro stay" style="background:#E7EEFF"><section class="intro-page on" style="--shape:#C9D8FF">
      <div class="intro-art" role="img" aria-label="The traveler arrives with a suitcase at a small hotel next to a house, under a map pin with a home on it.">
        <i class="intro-shape tri"></i><i class="intro-shape arc"></i><i class="intro-shape blob"></i><i class="intro-dot a"></i><i class="intro-dot b"></i><i class="intro-dot c"></i>
        <img class="intro-layer" src="img/intro/5-stay.webp" alt="" draggable="false"></div>
      <div class="intro-text"><h1>Where are<br>you staying?</h1><p>Your home or your hotel. Beacon saves the way back there and checks how far the nearest hospital is.</p></div>
      <div class="stay-choices">${typing
        ? `<form id="addr"><input class="field" id="address" placeholder="Street and number, city, country" autocomplete="street-address" aria-label="Your address"><button class="btn">Save this address</button></form><button class="link" id="other">Use my email instead</button>`
        : `<button class="btn" id="mail">Find my hotel in my email</button><p class="small" id="mailnote">Beacon looks only for hotel bookings, and reads them on this device.</p><button class="btn quiet" id="type">Type my address</button>`}
        <button class="link" id="skipstay">Skip</button></div>
    </section></div>`;
    $("#skipstay").onclick = next;
    const open = (start) => bookingScreen(app, { skip: next, back: next, start });
    $("#type")?.addEventListener("click", () => { typing = true; stay(); $("#address").focus(); });
    $("#other")?.addEventListener("click", () => { typing = false; stay(); });
    $("#addr")?.addEventListener("submit", (e) => { e.preventDefault(); const a = $("#address").value.trim(); if (a) open({ address: a }); });
    $("#mail")?.addEventListener("click", async () => open((await gmailAvailable()) ? { gmail: true } : null));
    // Without Gmail set up on this site she can still paste a booking: say so on the button.
    gmailAvailable().then((ok) => { if (!ok && $("#mail")) { $("#mail").textContent = "Add my hotel booking"; $("#mailnote").textContent = "Paste the confirmation email. Beacon reads it on this device."; } });
  }

  function draw() {
    // The intro asks for her location on its first screen, and its last screen leads straight into adding people.
    if (step === "intro") return intro(app, { done: () => { adding = true; next(); }, skip: () => go(skipTo(step)), allowLocation });
    if (step === "trip") return stay(); // "Where are you staying?"
    app.innerHTML = `<div class="onb">${screens[step]()}</div>`;
    $("#skip")?.addEventListener("click", () => go(skipTo(step)));
    $("#go")?.addEventListener("click", () => {
      if (step === "people") savePeople();
      next();
    });
    wire[step]?.();
  }

  // Asks the browser for her location. Resolves to "" when it is given, or to a short note when it is not.
  const allowLocation = () => new Promise((ok) => {
    if (!navigator.geolocation) return ok("");
    navigator.geolocation.getCurrentPosition((pos) => { ctx.onPosition(pos); ok(""); }, () => ok("Location is off. You can turn it on later in your browser's settings."), { enableHighAccuracy: true, timeout: 15000 });
  });
  const savePeople = () => { store.name = $("#me")?.value || store.name; };
  const wire = {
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
