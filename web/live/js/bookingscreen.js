// "Check your hotel": opened from Home, and offered (with Skip) near the end of first launch as
// "Traveling somewhere new?". With `skip` it's the onboarding version: Skip instead of Back, and it can be left
// while it runs (the result is saved and shows on Home).
// Booking text (Gmail, the sample, or pasted) -> hotel on the map, hospitals around it, the drive to the nearest
// one, and the 30-minute warning. The work is in bookingflow.js; this is the screen.
import { SAMPLE_BOOKING } from "../../js/booking.js";
import { checkBooking, savedBooking } from "./bookingflow.js";
import { gmailAvailable, readGmailBookings } from "./gmail.js";
import { googleMapsLink } from "../../js/trip.js";
import { sourceLabel } from "../../js/ai.js";
import { aiBadge } from "../../js/html.js";

const esc = (t) => String(t ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const STAGES = ["Reading your booking", "Finding your hotel on the map", "Looking for hospitals around it", "Checking the drive to the nearest one"];
const ERRORS = { "no-ai": "Beacon's AI isn't available right now. Try again in a moment.", unreadable: "Beacon couldn't find a hotel and town in that text.", "not-found": "Beacon couldn't find that hotel on the map." };
const GMAIL_ERRORS = { denied: "Gmail wasn't allowed. You can try the sample or paste a booking.", none: "No hotel bookings found in the last 6 months.", failed: "Couldn't reach Gmail. Try the sample or paste a booking." };

export function bookingScreen(app, { back, backIcon, skip = null }) {
  const saved = savedBooking();
  const s = { state: saved ? "done" : "idle", result: saved, stage: 0, hotel: null, paste: false, gmail: false, note: "" };
  const $ = (q) => app.querySelector(q);
  const tile = (warn) => `<div class="tile" style="background:${warn ? "var(--amber-tint)" : "var(--green-tint)"};color:${warn ? "var(--amber)" : "var(--green)"};width:36px;height:36px;border-radius:12px">${warn ? "!" : "✓"}</div>`;

  const body = {
    busy: () => `<img class="onb-img" src="img/onb-booking.png" alt="">
      <div class="onb-pad stack"><h1>Checking your booking</h1>
        <ol class="onb-steps" aria-live="polite">${STAGES.map((t, i) => `<li class="${i < s.stage ? "done" : i === s.stage ? "now" : ""}"><i></i>${i === 1 && s.hotel ? `Finding ${esc(s.hotel)} on the map` : t}</li>`).join("")}</ol>
        ${skip ? '<div class="grow"></div><button class="btn quiet" id="later">Keep going</button>' : ""}</div>`,
    done: () => {
      const r = s.result, b = r.booking, w = r.warning;
      return `<div class="onb-pad stack">
        <div class="card">${tile(false).replace("✓", "✉")}<div><div class="label">${esc(b.hotel)}</div><p class="small">${esc(b.checkIn ? `${b.checkIn} to ${b.checkOut}` : [b.city, b.country].filter(Boolean).join(", "))}</p>${aiBadge(sourceLabel(r.aiSource))}</div></div>
        <div class="card">${tile(w.warn)}<div><div class="label">${esc(w.text)}</div><p class="small">${r.hospitals ? `${r.hospitals.length} hospitals within 60 km` : "Hospitals not checked yet"}${r.nearest ? ` · <a class="link" target="_blank" rel="noopener" href="${googleMapsLink(r.at, r.nearest.at)}">Drive there in Google Maps</a>` : ""}</p></div></div>
        <p class="small">${r.sample ? "This was the sample, so nothing was saved." : "Saved on this phone, with the drive to the nearest hospital, so it works with no signal."} Hospitals and roads © OpenStreetMap contributors.</p>
        <div class="grow"></div><button class="btn" id="done">${skip ? "Next" : "Done"}</button><button class="btn quiet" id="again">Check another booking</button></div>`;
    },
    idle: () => `<img class="onb-img" src="img/onb-booking.png" alt="Map: the hotel, police and embassy inside a 30-minute drive, and no hospital">
      <div class="onb-pad stack"><h2>${skip ? "Traveling somewhere new?" : "Is there a hospital near your hotel?"}</h2>
        <p>${skip ? "Let Beacon scan your booking and find what you'll need: the hospitals near your hotel, the drive to the nearest one and the local emergency numbers." : "Beacon finds your hotel, the hospitals around it and the drive to the nearest one, and saves it for no signal."}</p>
        <div class="grow"></div>
        <button class="btn" id="${s.gmail ? "gmail" : "sample"}">${s.gmail ? "Let Beacon find my bookings" : "Try a sample booking"}</button>
        ${s.paste ? `<textarea class="field" id="text" placeholder="Paste your booking confirmation"></textarea><button class="btn quiet" id="check">Check this booking</button>` : '<button class="btn quiet" id="paste">Add a booking myself</button>'}
        ${s.gmail ? '<button class="link center-self" id="sample">Try a sample booking</button>' : ""}
        <p class="error">${esc(s.note)}</p>${skip ? '<button class="link center-self" id="skipbk">Skip for now</button>' : ""}</div>`,
  };

  const run = async (text) => {
    Object.assign(s, { state: "busy", stage: 0, hotel: null, note: "" }); draw();
    const r = await checkBooking(text, (msg, stage) => {
      s.stage = stage;
      if (stage === 1) s.hotel = msg.replace(/^Finding /, "").replace(/ on the map…$/, "");
      draw();
    });
    if (r.error) Object.assign(s, { state: "idle", note: ERRORS[r.error] });
    else Object.assign(s, { state: "done", result: r });
    draw();
  };

  function draw() {
    if (!app.querySelector(".onb.booking") && s.drawn) return; // she left the screen
    s.drawn = true;
    app.innerHTML = `<div class="onb booking"><div class="onb-top">${skip ? '<span class="small">Your trip</span><button class="link small" id="back" style="color:var(--muted)">Skip</button>' : `<button class="link small" id="back" aria-label="Back">${backIcon}</button><span class="small">Check your hotel</span><span></span>`}</div>${body[s.state]()}</div>`;
    $("#back").onclick = skip || back;
    $("#skipbk")?.addEventListener("click", skip);
    $("#later")?.addEventListener("click", skip);
    $("#done")?.addEventListener("click", back);
    $("#again")?.addEventListener("click", () => { Object.assign(s, { state: "idle", paste: true }); draw(); });
    $("#sample")?.addEventListener("click", () => run(SAMPLE_BOOKING));
    $("#paste")?.addEventListener("click", () => { s.paste = true; draw(); });
    $("#check")?.addEventListener("click", () => { const t = $("#text").value.trim(); if (t) run(t); });
    $("#gmail")?.addEventListener("click", async () => {
      const mails = await readGmailBookings();
      if (mails.error) { s.note = GMAIL_ERRORS[mails.error]; return draw(); }
      run(mails.slice(0, 2).join("\n\n----\n\n"));
    });
  }

  gmailAvailable().then((ok) => { s.gmail = ok; if (s.state === "idle" && app.querySelector(".onb.booking")) draw(); });
  draw();
}
