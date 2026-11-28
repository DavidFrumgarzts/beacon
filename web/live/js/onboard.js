// First launch: Figma "Onboarding v3". Each screen shows Beacon solving a problem, then asks for one thing.
// Order and skip rules: js/onboarding.js. Pictures: live/img/ (exported from Figma). Text and buttons are HTML.
import { store, cleanPhone, shortPhone } from "../../js/store.js";
import { nextStep, skipTo } from "../../js/onboarding.js";
import { SAMPLE_BOOKING } from "../../js/booking.js";
import { checkBooking } from "./bookingflow.js";
import { gmailAvailable, readGmailBookings } from "./gmail.js";
import { checkinLink } from "./answering.js";
import { googleMapsLink } from "../../js/trip.js";

const esc = (t) => String(t ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const TINTS = [["var(--blue-tint)", "var(--blue)"], ["var(--amber-tint)", "var(--amber)"], ["var(--green-tint)", "var(--green)"]];

// ctx: { city: () => ({name, country}), counts: () => ({hospitals, police, pharmacies, scams, researching}),
//        onPosition(pos), done() }
export function onboarding(app, ctx) {
  const $ = (s) => app.querySelector(s);
  let step = "night", booking = { state: "idle" }, note = "", readyTimer = null, adding = false;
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
      <div class="grow"></div>
      ${store.contacts.length ? '<button class="btn quiet" id="link">Send them their check-in link</button>' : ""}
      <button class="btn" id="go" ${store.contacts.length ? "" : "disabled"}>Continue</button>`;

  const screens = {
    night: () => `${top("Lapa, Rio de Janeiro · 1:40 a.m.")}
      <img class="onb-img" src="img/onb-rio.png" alt="Map: his map's route goes through a dangerous area; Beacon's route goes around it">
      <div class="onb-pad stack"><h2 class="onb-story">An American tourist was walking back from a bar in Rio at night. His map took the quickest way, into a dangerous area, and never warned him. Beacon shows you the areas to avoid and walks you around them.</h2>
      <button class="btn" id="go">Next</button>
      <p class="small center-text">Areas from official travel advice (New Zealand's SafeTravel).</p></div>`,

    booking: () => {
      if (booking.state === "busy") return `${top("With Beacon, before the trip")}
        <div class="onb-scan"><img class="onb-img" src="img/onb-booking.png" alt=""><span class="onb-ping"></span><span class="onb-ping late"></span></div>
        <div class="onb-pad stack"><h1>Checking your booking</h1>${stepList()}
          <p class="small">About half a minute. You can keep going: Beacon tells you when it's ready.</p>
          <div class="grow"></div><button class="btn" id="later">Keep going</button></div>`;
      if (booking.state === "done") {
        const r = booking.result, b = r.booking, w = r.warning;
        return `${top("With Beacon, before the trip")}<div class="onb-pad stack">
          ${card("Found your booking", esc(`${b.hotel}${b.checkIn ? `, ${b.checkIn} to ${b.checkOut}` : ""}`), "var(--blue-tint)", "var(--blue)", "✉")}
          <div class="card" style="${w.warn ? "" : ""}"><div class="tile" style="background:${w.warn ? "var(--amber-tint)" : "var(--green-tint)"};color:${w.warn ? "var(--amber)" : "var(--green)"};width:36px;height:36px;border-radius:12px">${w.warn ? "!" : "✓"}</div>
            <div><div class="label">${esc(w.text)}</div><p class="small">${r.hospitals ? `${r.hospitals.length} hospitals within 60 km` : "Hospitals not checked yet"}${r.nearest ? ` · <a class="link" target="_blank" rel="noopener" href="${googleMapsLink(r.at, r.nearest.at)}">Drive there in Google Maps</a>` : ""}</p></div></div>
          <p class="small">${r.sample ? "This was the sample, so nothing was saved." : "Saved on this phone, with the drive to the nearest hospital, so it works with no signal."} Hospitals and roads © OpenStreetMap contributors.</p>
          <div class="grow"></div><button class="btn" id="go">Next</button></div>`;
      }
      return `${top("With Beacon, before the trip")}
        <div class="onb-pad">${card("Found your booking", "Haveli Inn, Mar 3 to 7 · from your email", "var(--blue-tint)", "var(--blue)", "✉")}</div>
        <img class="onb-img" src="img/onb-booking.png" alt="Map: the hotel, police and embassy inside a 30-minute drive, and no hospital">
        <div class="onb-pad stack">
          ${card("No hospital within a 30-min drive", "Nearest: Jodhpur, 3 h 40. Pick a hotel closer to one, or keep the route saved.", "var(--amber-tint)", "var(--amber)", "!")}
          <div class="grow"></div>
          <button class="btn" id="${booking.gmail ? "gmail" : "sample"}">${booking.gmail ? "Let Beacon find my bookings" : "Try a sample booking"}</button>
          <p class="small center-text">Beacon reads booking emails only, and keeps them on your phone.</p>
          ${booking.paste ? `<textarea class="field" id="text" placeholder="Paste your booking confirmation"></textarea><button class="btn quiet" id="check">Check this booking</button>` : '<button class="btn quiet" id="paste">Add a booking myself</button>'}
          ${booking.gmail ? '<button class="link center-self" id="sample">Try a sample booking</button>' : ""}
          <p class="error">${esc(note)}</p></div>`;
    },

    location: () => `${top("Walking back at night")}<div class="onb-pad">${bubble("Way back to my hotel")}</div>
      <img class="onb-img" src="img/onb-way.png" alt="Map: the fastest way goes through a dangerous area; Beacon's way stays on the main road">
      <div class="onb-pad stack">${card("Beacon · 15 min on the main road", "Avoids places that official reports name as dangerous at night. 3 minutes longer.", "var(--blue-tint)", "var(--blue)", "→")}
      <div class="grow"></div><button class="btn" id="allow">Allow location</button><p class="error">${esc(note)}</p>
      <p class="small center-text">Used on your phone for routes and nearby help. Beacon never tracks you.</p></div>`,

    nosignal: () => `${top("In a small town in India, no signal")}<div class="onb-pad stack">
      <span class="chip" style="align-self:flex-start">✈ Airplane mode · no signal</span>${bubble("I feel very sick. Where do I go?")}
      <div class="card col"><h2>Call 108 for an ambulance now</h2><p>The nearest hospital is AIIMS Jodhpur, 3 h 40 by car. The route is saved on your phone. Pharmacy Gupta Medical is 4 min away, open until 11 p.m.</p>
        <img class="onb-img" style="border-radius:14px" src="img/onb-nosignal.png" alt="The saved route to the hospital"><span class="badge">On this phone · no internet used</span></div>
      <div class="grow"></div><span class="btn red onb-demo" aria-hidden="true">Call ambulance 108</span><button class="btn quiet" id="go">Next</button></div>`,

    people: () => `${top()}<div class="onb-pad stack"><h1>Add people who can check on you</h1>
      ${card("They can ask how you are, any time", "Even when you have no connection or can't answer. Beacon replies for you with where you are and where you came from.", "var(--blue-tint)", "var(--blue)", "?")}
      ${card("If something's off, they hear first", "Stopped too long on your way back, or an SOS: Beacon messages them by itself.", "var(--amber-tint)", "var(--amber)", "!")}
      ${card("Only they can read it", "Locked for them. Nothing readable is kept on Beacon's servers.", "var(--green-tint)", "var(--green)", "✓")}
      ${adding || store.contacts.length ? peopleForm() : `<div class="bubble beacon" style="align-self:flex-start;padding:8px 14px">Mom: All OK? 🙂</div>
      <div class="card col onb-answer"><span class="small" style="color:var(--blue)">Beacon, for Julia</span><p>Julia is walking back on the main road, 6 min from her hotel. She left the bar at 23:20.</p>
        <p class="small">📍 MI Road, Jaipur · 26.9157, 75.8069 <span class="link">Open map</span></p><p class="small" style="color:var(--green)">✓ Not in a dangerous area</p></div>
      <div class="grow"></div><button class="btn" id="addpeople">Add trusted people</button>`}
      <p class="small center-text">You see every answer Beacon sends, and you can pause it any time.</p></div>`,

    danger: () => `${top("What Mom gets, without asking")}<div class="onb-pad stack">
      <div class="card col"><span class="small"><i class="dot" style="background:var(--red)"></i> Beacon, for Julia · now</span><h2>Julia just walked into a dangerous area</h2>
        <p class="small">Official reports name this area as dangerous at night. She hasn't pressed SOS. Beacon told her too.</p>
        <img class="onb-img" style="border-radius:14px" src="img/onb-danger.png" alt="Map: Julia inside an area marked dangerous">
        <p class="small">📍 Near Station Road, Jaipur <span class="link">Open map</span></p>
        <div class="onb-two"><span class="btn onb-demo" aria-hidden="true">Call Julia</span><span class="btn red onb-demo" aria-hidden="true">Police 112</span></div></div>
      <p class="small">What Julia sees on her phone</p>
      <div class="card col"><div class="row" style="gap:10px;align-items:flex-start;flex-wrap:nowrap"><div class="tile" style="background:var(--red-tint);color:var(--red);width:22px;height:22px;border-radius:7px;font-size:13px">!</div>
        <div><div class="label">You're in a dangerous area</div><p class="small">Mom, Dad and Alwis were told. The busy road is 2 min to your left.</p></div></div>
        <div class="onb-two"><span class="btn quiet onb-demo" aria-hidden="true">✓ I'm OK, tell them</span><span class="btn red onb-demo" aria-hidden="true">Hold for SOS</span></div></div>
      <div class="grow"></div><button class="btn" id="go">Next</button></div>`,

    sos: () => `${top("If something happens")}<div class="onb-pad stack">
      <span class="btn red onb-demo" aria-hidden="true">Hold for SOS · works with no signal</span>
      <div class="label" style="color:var(--green)">✓ Mom, Dad and Alwis got everything</div>
      <div class="card col"><p class="label">Julia needs help: being followed on Station Road, Jaipur. 23:58.</p>
        <p class="small">Live map of where she is · her route from the last hour · hotel: Haveli Inn · Call Julia, or police 112.</p></div>
      <p class="small">Call with one tap</p>
      <div class="onb-call red"><span>Police 112</span><span>Call</span></div>
      <div class="onb-call"><span>Ambulance 108</span><span class="link">Call</span></div>
      <div class="onb-call"><span><b>US Embassy</b><br><span class="small">New Delhi · 24-hour line for US citizens</span></span><span class="link">Call</span></div>
      <div class="grow"></div><button class="btn" id="go">Next</button></div>`,

    late: () => `${top("Walking back late at night")}
      <div class="onb-scan"><img class="onb-img" src="img/onb-late.png" alt="Map: police, a 24-hour pharmacy and the hotel ringed in yellow">
        <div class="card onb-banner"><i class="dot" style="background:var(--yellow)"></i><span class="label">It's 23:40. Safe places near you are lit up.</span></div></div>
      <div class="onb-pad stack"><div class="card col onb-list">
        <p><i class="dot" style="background:var(--yellow)"></i><b>Police station</b> <span class="small">3 min walk · open 24 h</span></p>
        <p><i class="dot" style="background:var(--yellow)"></i><b>City Pharmacy</b> <span class="small">4 min · open 24 h</span></p>
        <p><i class="dot" style="background:var(--yellow)"></i><b>Haveli Inn</b> <span class="small">your hotel · 6 min · open all night</span></p></div>
      <div class="grow"></div><button class="btn" id="go">Next</button></div>`,

    scan: () => `${top("Taking out cash at night")}<div class="onb-pad stack">
      <div class="bubble you onb-photo" style="align-self:flex-end"><img src="img/onb-atm.jpg" alt="A street ATM with a bulky card reader fitted over the slot"><span>Is this legit?</span></div>
      <div class="card col"><h2>It's a scam. Don't use this ATM.</h2><p>There's a skimmer on the card slot: a fake reader that copies your card, while a hidden camera films your PIN. Travelers report these on street ATMs in Jaipur.</p>
        <p class="small" style="background:var(--amber-tint);padding:10px 12px;border-radius:12px;color:var(--ink)">Cancel, take your card and walk away. Use an ATM inside a bank, and cover the keypad when you type your PIN.</p>
        <span class="badge" style="color:var(--blue)">Reported by travelers in Jaipur · 6 sources</span></div>
      <div class="grow"></div><button class="btn" id="allow">Allow camera</button><p class="error">${esc(note)}</p>
      <p class="small center-text">Only when you take a photo to check. Beacon doesn't keep your photos.</p></div>`,

    ready: () => {
      const c = ctx.city(), n = ctx.counts(), name = c.name || "your city";
      const row = (title, detail, done, [tint, color, glyph]) => `<div class="card"><div class="tile" style="background:${tint};color:${color};width:36px;height:36px;border-radius:12px">${glyph}</div><div class="grow"><div class="label">${title}</div><p class="small">${detail}</p></div><span class="stamp" style="color:${done ? "var(--green)" : "var(--muted)"}">${done ? "DONE" : "…"}</span></div>`;
      return `<div class="onb-pad stack" style="padding-top:56px"><h1>Getting ${esc(name)} ready</h1>
        ${!c.name ? '<p class="small">Turn on location so Beacon knows which city you\'re in. You can start now; it fills in by itself.</p>' : ""}
        ${row(`${n.hospitals} hospitals`, n.nearestHospital ? `Nearest: ${esc(n.nearestHospital)}` : "Near you, open 24 hours", n.placesDone, ["var(--red-tint)", "var(--red)", "+"])}
        ${row(`${n.police} police stations`, "Near you", n.placesDone, ["var(--blue-tint)", "var(--blue)", "◆"])}
        ${row(`${n.pharmacies} 24-hour pharmacies`, "Near you", n.placesDone, ["var(--green-tint)", "var(--green)", "✚"])}
        ${row(`${n.scams} scams travelers report`, n.researching ? "Looking up reports…" : "Checked when you scan a photo", !n.researching && n.scams > 0, ["var(--amber-tint)", "var(--amber)", "!"])}
        ${row(n.areasResearching ? "Areas to avoid at night" : `${n.areas} ${n.areas === 1 ? "area" : "areas"} to avoid at night`, n.areasResearching ? "Reading travel advice, news and travelers' reports…" : n.areas ? "From travel advice and Beacon's list. Your routes go around them." : "None found in travel advice yet", !n.areasResearching, ["var(--red-tint)", "var(--red)", "◐"])}
        <p class="small">Saved on your phone, so it all works with no signal.</p>
        <div class="grow"></div><button class="btn" id="go">Start exploring${c.name ? ` ${esc(c.name)}` : ""}</button></div>`;
    },
  };

  // The booking check keeps running while she goes on. Its 4 stages, shown as a list that ticks off.
  const STAGES = ["Reading your booking", "Finding your hotel on the map", "Looking for hospitals around it", "Checking the drive to the nearest one"];
  const stepList = () => `<ol class="onb-steps" aria-live="polite">${STAGES.map((t, i) => {
    const label = i === 1 && booking.hotel ? `Finding ${esc(booking.hotel)} on the map` : t;
    return `<li class="${i < booking.stage ? "done" : i === booking.stage ? "now" : ""}"><i></i>${label}</li>`; }).join("")}</ol>`;
  // On the other screens: a small card while it runs, then "Your booking is checked" with a way to see it.
  // Painted on its own, so progress never redraws (and empties) a screen she's typing in.
  function paintBanner() {
    const el = $("#bk"); if (!el) return;
    let html = "";
    if (step !== "booking" && step !== "night") {
      if (booking.state === "busy") html = `<div class="card onb-note"><span class="onb-spin"></span><div class="grow"><div class="label">Checking your booking</div><p class="small">${esc(STAGES[booking.stage] || "")}…</p></div></div>`;
      else if (booking.state === "done" && !booking.seen) { const w = booking.result.warning; html = `<button class="card onb-note" id="seebk"><div class="tile" style="background:${w.warn ? "var(--amber-tint)" : "var(--green-tint)"};color:${w.warn ? "var(--amber)" : "var(--green)"};width:36px;height:36px;border-radius:12px">${w.warn ? "!" : "✓"}</div><div class="grow"><div class="label">Your booking is checked</div><p class="small">${esc(w.text)}</p></div><span class="link small">See</span></button>`; }
      else if (booking.failed) html = `<button class="card onb-note" id="seebk"><div class="grow"><div class="label">Couldn't check your booking</div><p class="small">${esc(booking.failed)}</p></div><span class="link small">Try again</span></button>`;
    }
    el.innerHTML = html;
    el.querySelector("#seebk")?.addEventListener("click", () => {
      const msg = booking.failed; booking = { ...booking, seen: true, failed: null, returnTo: step }; go("booking");
      if (msg) { note = msg; draw(); }
    });
  }

  function draw() {
    app.innerHTML = `<div class="onb"><div id="bk" class="onb-pad"></div>${screens[step]()}</div>`;
    paintBanner();
    $("#later")?.addEventListener("click", next);
    $("#skip")?.addEventListener("click", () => go(skipTo(step)));
    $("#go")?.addEventListener("click", () => {
      if (step === "people") savePeople();
      if (step === "booking" && booking.returnTo) { const back = booking.returnTo; booking.returnTo = null; return go(back); } // back to where she was
      next();
    });
    wire[step]?.();
  }

  const runBooking = async (text) => {
    booking = { ...booking, state: "busy", stage: 0, hotel: null, seen: false, failed: null }; draw();
    const r = await checkBooking(text, (s, stage) => {
      booking.stage = stage;
      if (stage === 1) booking.hotel = s.replace(/^Finding /, "").replace(/ on the map…$/, "");
      step === "booking" ? draw() : paintBanner();
    });
    if (r.error) {
      const msg = { "no-ai": "Beacon's AI isn't available right now. Try again in a moment.", unreadable: "Beacon couldn't find a hotel and town in that text.", "not-found": "Beacon couldn't find that hotel on the map." }[r.error];
      booking = { ...booking, state: "idle" };
      if (step === "booking") { note = msg; return draw(); }
      booking.failed = msg; return paintBanner();
    }
    booking = { ...booking, state: "done", result: r, stage: 4, seen: step === "booking" };
    step === "booking" ? draw() : paintBanner();
  };
  const savePeople = () => { store.name = $("#me")?.value || store.name; };
  const wire = {
    booking: () => {
      $("#sample")?.addEventListener("click", () => runBooking(SAMPLE_BOOKING));
      $("#paste")?.addEventListener("click", () => { booking.paste = true; draw(); });
      $("#check")?.addEventListener("click", () => { const t = $("#text").value.trim(); if (t) runBooking(t); });
      $("#gmail")?.addEventListener("click", async () => {
        const mails = await readGmailBookings();
        if (mails.error) { note = { denied: "Gmail wasn't allowed. You can try the sample or paste a booking.", none: "No hotel bookings found in the last 6 months.", failed: "Couldn't reach Gmail. Try the sample or paste a booking." }[mails.error]; return draw(); }
        runBooking(mails.slice(0, 2).join("\n\n----\n\n"));
      });
    },
    location: () => $("#allow").addEventListener("click", () => {
      if (!navigator.geolocation) return next();
      navigator.geolocation.getCurrentPosition((pos) => { ctx.onPosition(pos); next(); }, () => { note = "Location is off. You can turn it on later in your browser's settings."; draw(); setTimeout(() => step === "location" && next(), 1800); }, { enableHighAccuracy: true, timeout: 15000 });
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
        const link = await checkinLink(ctx.city());
        if (!link) { note = "Beacon needs a connection once to make the link."; return draw(); }
        location.href = `sms:${store.contacts.map((c) => c.phone).join(",")}?&body=${encodeURIComponent(`${store.name || "I"} added you to Beacon. Open this to see how ${store.name || "I"} ${store.name ? "is" : "am"} any time, and tap "Get alerts on this phone": ${link}`)}`;
      });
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

  gmailAvailable().then((ok) => { booking.gmail = ok; if (step === "booking") draw(); });
  draw();
}
