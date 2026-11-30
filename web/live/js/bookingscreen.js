// "Where you're staying": opened from Home, and offered (with Skip) near the end of first launch as
// "Traveling somewhere new?". With `skip` it's the onboarding version: Skip instead of Back, and it can be left
// while it runs (the result is saved and shows on Home).
// Booking text (Gmail, the sample, or pasted) -> hotel on the map, hospitals around it, the drive to the nearest
// one, and the 30-minute warning. The work is in bookingflow.js; this is the screen.
import { SAMPLE_BOOKING } from "../../js/booking.js";
import { checkBooking, checkAddress, savedBooking } from "./bookingflow.js";
import { gmailAvailable, readGmailBookings } from "./gmail.js";
import { googleMapsLink } from "../../js/trip.js";
import { suggestUnder } from "./suggest.js";
import { withDetails } from "../../js/details.js";

const esc = (t) => String(t ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const STAGES = ["Reading your booking", "Finding your hotel on the map", "Looking for hospitals around it", "Checking the drive to the nearest one"];
const ERRORS = { "no-ai": "Beacon couldn't read your booking right now. Try again in a moment.", unreadable: "Beacon couldn't find a hotel and town in that text.", "not-found": "Beacon couldn't find that hotel on the map." };
const GMAIL_ERRORS = { denied: "Gmail wasn't allowed. You can try the sample or paste a booking.", none: "No hotel bookings found in the last 6 months.", failed: "Couldn't reach Gmail. Try the sample or paste a booking." };

// start: { address, picked? } checks an address she typed or a suggestion she tapped; { gmail: true } goes straight to
// her booking emails (all from the "Where are you staying?" screen in onboard.js).
// From Home: the saved place with "Change address", or (nothing saved, or ask: true) the form for typing one.
// near: () => {lat, lng} | null, so suggestions start near her.
export function bookingScreen(app, { back, backIcon, skip = null, start = null, ask = false, near = () => null }) {
  const saved = start || ask ? null : savedBooking();
  const s = { state: saved ? "done" : skip || start ? "idle" : "address", typedText: "", result: saved, stage: 0, hotel: null, paste: false, gmail: false, note: "" };
  const $ = (q) => app.querySelector(q);
  const tile = (warn) => `<span class="tile" style="background:${warn ? "var(--amber-tint)" : "var(--green-tint)"};color:${warn ? "var(--amber)" : "var(--green)"};width:36px;height:36px;border-radius:12px">${warn ? "!" : "✓"}</span>`;

  const body = {
    busy: () => `<div class="hotel-art"><img src="img/intro/5-stay.webp" alt=""></div>
      <div class="onb-pad stack"><h1>${s.typed ? "Checking your address" : "Checking your booking"}</h1>
        <ol class="onb-steps" aria-live="polite">${STAGES.map((t, i) => s.typed && i === 0 ? "" : s.typed && i === 1 ? `<li class="${i < s.stage ? "done" : i === s.stage ? "now" : ""}"><i></i>Finding your address on the map</li>` : `<li class="${i < s.stage ? "done" : i === s.stage ? "now" : ""}"><i></i>${i === 1 && s.hotel ? `Finding ${esc(s.hotel)} on the map` : t}</li>`).join("")}</ol>
        ${skip ? '<div class="grow"></div><button class="btn quiet" id="later">Keep going</button>' : ""}</div>`,
    done: () => {
      const r = s.result, b = r.booking, w = r.warning;
      // A tap opens where an address came from and how many hospitals there are. The dates and city of a booking
      // (is it the right one?), the warning, "not checked yet" and the drive always show.
      const line = (warn, title, under = "") => `${warn}<span class="grow"><span class="label">${esc(title)}</span>${under ? `<span class="small">${esc(under)}</span>` : ""}</span>`;
      const from = tile(false).replace("✓", r.typed ? "⌂" : "✉");
      return `<div class="onb-pad stack">
        <div class="card">${r.typed
          ? withDetails({ id: "d-address", about: "this address", tapRow: true, row: line(from, b.hotel), details: '<p class="small">The address you typed</p>' })
          : line(from, b.hotel, b.checkIn ? `${b.checkIn} to ${b.checkOut}` : [b.city, b.country].filter(Boolean).join(", "))}</div>
        <div class="card col">${r.hospitals
          ? withDetails({ id: "d-hospitals", about: "the hospitals", tapRow: true, row: line(tile(w.warn), w.text), details: `<p class="small">${r.hospitals.length} hospitals within 60 km</p>` })
          : `<div class="details-main">${line(tile(w.warn), w.text, "Hospitals not checked yet")}</div>`}${r.nearest ? `<a class="link drive" target="_blank" rel="noopener" href="${googleMapsLink(r.at, r.nearest.at)}">Drive there in Google Maps</a>` : ""}</div>
        ${r.sample ? '<p class="small">This was the sample, so nothing was saved.</p>' : r.exact === false ? '<p class="small">Beacon found the town, not the street. Add the street so Home can show the way.</p>' : ""}
        <div class="grow"></div><button class="btn" id="done">${skip ? "Next" : "Done"}</button>${skip ? '<button class="btn quiet" id="again">Check another booking</button>' : '<button class="btn quiet" id="change">Change address</button>'}</div>`;
    },
    address: () => `<div class="hotel-art"><img src="img/intro/5-stay.webp" alt=""></div>
      <div class="onb-pad stack"><h1>Where are you staying?</h1>
        <form class="stack" id="addr"><input class="field" id="address" placeholder="Street and number, city, country" autocomplete="off" aria-label="Your address" value="${esc(s.typedText)}"><div id="found"></div>
          <p class="error" role="status">${esc(s.note)}</p><button class="btn">Save this address</button></form>
        <button class="btn quiet" id="booking">Add my hotel booking</button>
        <button class="link center-self" id="cancel">Cancel</button></div>`,
    idle: () => `<div class="hotel-art"><img src="img/intro/5-stay.webp" alt="The traveler arrives with a suitcase at a small hotel."></div>
      <div class="onb-pad stack"><h2>${skip ? "Traveling somewhere new?" : "Is there a hospital near your hotel?"}</h2>
        <div class="grow"></div>
        <button class="btn" id="${s.gmail ? "gmail" : "sample"}">${s.gmail ? "Let Beacon find my bookings" : "Try a sample booking"}</button>
        ${s.paste ? `<textarea class="field" id="text" placeholder="Paste your booking confirmation"></textarea><button class="btn quiet" id="check">Check this booking</button>` : '<button class="btn quiet" id="paste">Add a booking myself</button>'}
        ${s.gmail ? '<button class="link center-self" id="sample">Try a sample booking</button>' : ""}
        <p class="error">${esc(s.note)}</p>${skip ? '<button class="link center-self" id="skipbk">Skip for now</button>' : ""}</div>`,
  };

  const run = async (text, typed = false, picked = null) => {
    if (typed) s.typedText = text;
    Object.assign(s, { state: "busy", stage: typed ? 1 : 0, hotel: null, note: "", typed }); draw();
    const r = await (typed ? checkAddress : checkBooking)(text, (msg, stage) => {
      s.stage = stage;
      if (stage === 1) s.hotel = msg.replace(/^Finding /, "").replace(/ on the map…$/, "");
      draw();
    }, picked);
    if (r.error) Object.assign(s, { state: typed && !skip ? "address" : "idle", paste: !typed && s.paste, note: typed ? "Beacon couldn't find that address on the map. Try adding the city and country." : ERRORS[r.error] });
    else Object.assign(s, { state: "done", result: r });
    draw();
  };

  function draw() {
    if (!app.querySelector(".onb.booking") && s.drawn) return; // she left the screen
    s.drawn = true;
    app.innerHTML = `<div class="onb booking"><div class="onb-top">${skip ? '<span class="small">Your trip</span><button class="link small" id="back" style="color:var(--muted)">Skip</button>' : `<button class="link small" id="back" aria-label="Back">${backIcon}</button><span class="small">Where you're staying</span><span></span>`}</div>${body[s.state]()}</div>`;
    $("#back").onclick = skip || back;
    $("#skipbk")?.addEventListener("click", skip);
    $("#later")?.addEventListener("click", skip);
    $("#done")?.addEventListener("click", back);
    $("#again")?.addEventListener("click", () => { Object.assign(s, { state: "idle", paste: true }); draw(); });
    $("#change")?.addEventListener("click", () => { Object.assign(s, { state: "address", typedText: "", note: "" }); draw(); $("#address")?.focus(); });
    $("#booking")?.addEventListener("click", () => { Object.assign(s, { state: "idle", paste: true, note: "" }); draw(); });
    $("#cancel")?.addEventListener("click", back);
    if ($("#addr")) {
      const field = $("#address");
      $("#addr").onsubmit = (e) => { e.preventDefault(); const a = field.value.trim(); if (a) run(a, true); };
      suggestUnder(field, $("#found"), near, (x) => run([x.name, x.where].filter(Boolean).join(", "), true, x));
    }
    $("#sample")?.addEventListener("click", () => run(SAMPLE_BOOKING));
    $("#paste")?.addEventListener("click", () => { s.paste = true; draw(); });
    $("#check")?.addEventListener("click", () => { const t = $("#text").value.trim(); if (t) run(t); });
    $("#gmail")?.addEventListener("click", gmail);
  }

  const gmail = async () => {
    const mails = await readGmailBookings();
    if (mails.error) { s.note = GMAIL_ERRORS[mails.error]; return draw(); }
    run(mails.slice(0, 2).join("\n\n----\n\n"));
  };
  gmailAvailable().then((ok) => { s.gmail = ok; if (s.state === "idle" && app.querySelector(".onb.booking")) draw(); });
  draw();
  if (start?.address) run(start.address, true, start.picked || null);
  else if (start?.gmail) gmail();
}
