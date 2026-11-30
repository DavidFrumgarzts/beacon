// Beacon live: the same app as the Lapa demo, on a real street map, in whatever city you are.
// Your city, its emergency numbers and its scams come from where the phone says you are (city.js).
// Screens: setup -> home -> (ask | scan | sos -> sent). Each builds its HTML into #app and wires its buttons.
// Works offline once opened: the page is saved by sw.js, nearby places are saved in the browser,
// and Ask, Scan and SOS need no signal. The map's street tiles need a connection (the tile provider doesn't allow saving them).
import { facingFrom } from "../../js/facing.js";
import { store, cleanPhone, joinNames } from "../../js/store.js";
import { askAi, warmUp } from "../../js/ai.js";
import { scanScreen } from "./scan.js";
import { recommends, judge } from "../../js/scams.js";
import { shareText } from "../../js/share.js";
import { OFF_TOPIC, SCOPE, isOffTopic, isUrgent } from "../../js/scope.js";
import { placesAround, nearest, saved, meters, oneEach, nearestPerKind, FAR } from "./places.js";
import { city, scamsHere, savedAt, fromMemory, arriveAt, research, numbers } from "./city.js";
import { savedTrip, planTrip, routeTo, wayBack, findPlace, addMyArea, areasNow, areasAllNight, tripGraph, rerouteTrip, saveStreets } from "./trips.js";
import { drawExtras, drawAreas } from "./routemap.js";
import { researchedAreas, researchAreas, findCity, areaState, askOnline } from "./areasearch.js";
import { cityAsked } from "../../js/arearesearch.js";
import { areaLines } from "../../js/areas.js";
import { phoneFit } from "../../js/phonefit.js";
import { holdButton } from "./holdbutton.js";
import { loadZones, zonesAround } from "./unsafezones.js";
import { zonesToShow } from "../../js/unsafe.js";
import { addBaseMap, loadVectorMap, GLOBE_BELOW, placeAt } from "./basemap.js";
import { recordTrail, startAnswering, startSaving, checkinLink, paused, setPaused, turnOffLink, trail } from "./answering.js";
import { sendAlert, alertsSent, alertWaiting } from "./notify.js";
import { dangerAlerts, stoppedMinutes, shouldAlertStill, watchRoute, routeIsLate } from "../../js/alerts.js";
import { onboarding } from "./onboard.js";
import { bookingScreen } from "./bookingscreen.js";
import { aiScreen } from "./aiscreen.js";
import { withDetails, redrawBox } from "../../js/details.js";
import { savedBooking } from "./bookingflow.js";
import { suggest, PAUSE_MS } from "./suggest.js";
import { exactStay, quietStay, houseTap, tooFar, MAX_WALK_M, THERE_M } from "../../js/stay.js";
import { DANGER_ADVICE, endOf, routeSummary, routeWarnings } from "../../js/routecard.js";
import { hasArrived, metresToEdge, navStatus, navShot, screenOnFor } from "../../js/navigate.js";
import { openNavView } from "./navview.js";
import { hospitalsAround, saveHospitalDrive, savedHospitalDrive } from "./drive.js";
import { driveText, googleMapsLink } from "../../js/trip.js";
import { placeFromPlan, isPlanning, destinationFrom } from "../../js/trip.js";

// Phone-frame demo only (web/phone/): ?frame=phone adds the iPhone safe areas and stops texts and calls.
if (new URLSearchParams(location.search).get("frame") === "phone") await import("../../phone/frame.js");

const app = document.getElementById("app");
phoneFit(app, (a) => a.querySelector(":scope > .intro")?.style.background); // picture screens color the whole page
const $ = (s) => app.querySelector(s);
// For testing only: /live/?showAi adds "AI in Beacon" to More, with where each answer ran. Off in the normal app.
const showAi = new URLSearchParams(location.search).has("showAi");
const esc = (t) => String(t).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const here = { at: null, places: saved()?.places || [] }; // at = your real GPS position, null until the phone gives it
const where = () => here.at || city.at; // null until the phone (or the last visit) says where you are
const police = () => numbers().police;
const inCity = () => (city.name ? ` in ${city.name}` : "");
const dist = (m) => (m < 1000 ? `${m} m` : `${(m / 1000).toFixed(1)} km`);
const KIND_LABEL = { police: "Police station", hospital: "Hospital", pharmacy: "24-hour pharmacy" };
const KIND_COLOR = { police: "#2F6BFF", hospital: "#E5484D", pharmacy: "#22A06B" };
// White symbols inside the map badges (docs/design/landmarks): shield, cross, pill.
const BADGE = {
  police: '<svg viewBox="0 0 26 26"><path d="M13,6.3 l5,2 v3.7 c0,3.3 -2.2,5.5 -5,6.6 c-2.8,-1.1 -5,-3.3 -5,-6.6 v-3.7 z" fill="#fff"/></svg>',
  hospital: '<svg viewBox="0 0 26 26"><rect x="11.2" y="7" width="3.6" height="12" rx="1" fill="#fff"/><rect x="7" y="11.2" width="12" height="3.6" rx="1" fill="#fff"/></svg>',
  pharmacy: '<svg viewBox="0 0 26 26"><g transform="rotate(-45 13 13)"><rect x="7" y="10" width="12" height="6" rx="3" fill="none" stroke="#fff" stroke-width="1.8"/><path d="M13 10v6" stroke="#fff" stroke-width="1.8"/><path d="M13.9 10.9h3.1a2.1 2.1 0 010 4.2h-3.1z" fill="#fff"/></g></svg>',
};
const icon = {
  arrow: '<svg viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14M13 6l6 6-6 6"/></svg>',
  help: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="3.8"/><path d="M5.6 5.6l3.700 3.700M14.700 14.700l3.700 3.700M18.400 5.600l-3.700 3.700M9.300 14.700l-3.700 3.700"/></svg>',
  more: '<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="5" cy="12" r="1.9"/><circle cx="12" cy="12" r="1.9"/><circle cx="19" cy="12" r="1.9"/></svg>',
  down: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 9.500l6 6 6-6"/></svg>',
  close: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><path d="M6 6l12 12M18 6L6 18"/></svg>',
  back: '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M19 12H5M11 6l-6 6 6 6"/></svg>',
  chip: '<svg viewBox="0 0 24 24" fill="none" stroke="#2F6BFF" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="6" y="6" width="12" height="12" rx="2"/><rect x="10" y="10" width="4" height="4"/><path d="M9 3v3M15 3v3M9 18v3M15 18v3M3 9h3M3 15h3M18 9h3M18 15h3"/></svg>',
  pause: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M10 9v6M14 9v6"/></svg>',
  people: '<svg viewBox="0 0 24 24" fill="none" stroke="#2F6BFF" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="8" r="3.4"/><path d="M2.800 19.500c0-3.400 2.700-5.500 6.200-5.500s6.200 2.100 6.200 5.500z"/><path d="M15.200 4.900a3.400 3.400 0 010 6.200M17.200 14.600c2.400.6 4 2.400 4 4.900h-3"/></svg>',
  check: '<svg viewBox="0 0 24 24" fill="none" stroke="#22A06B" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>',
  warn: '<svg viewBox="0 0 24 24" aria-label="Warning" role="img"><path d="M12 3.500l9.500 17h-19z" fill="#E07A2B" stroke="#E07A2B" stroke-width="1.500" stroke-linejoin="round"/><path d="M12 10v4.500M12 17.500v.1" stroke="#fff" stroke-width="2" stroke-linecap="round"/></svg>',
  locate: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20.500 3.500L3 10.700l7.200 3.100 3.100 7.200z" fill="#2F6BFF"/></svg>',
  house: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 11l8-7 8 7v8a1 1 0 01-1 1h-4v-6h-6v6H5a1 1 0 01-1-1z"/></svg>',
  camera: '<svg viewBox="0 0 24 24" fill="none" stroke="#2F6BFF" stroke-width="2" stroke-linejoin="round"><path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/></svg>',
  phone: '<svg viewBox="0 0 24 24" fill="none" stroke="#E5484D" stroke-width="2" stroke-linejoin="round"><path d="M5 4h4l2 5-2.5 1.5a11 11 0 005 5L15 13l5 2v4a2 2 0 01-2 2A16 16 0 013 6a2 2 0 012-2z"/></svg>',
};
const inThisCity = (at) => (at && where() && meters(where(), { lat: at[0], lng: at[1] }) < 30000 ? at : null); // only a hotel in the city she's in
const savedHotel = () => inThisCity(exactStay(savedBooking())?.at);
// The saved hospital drive, only when it was worked out near where she is now (never another city's).
const driveHere = () => { const d = savedHospitalDrive(); return d && where() && meters(where(), { lat: d.from[0], lng: d.from[1] }) < 5000 ? d : null; };
const homeName = () => (savedTrip()?.homeIsHotel ? "home" : "where you started");
const compassWord = { N: "north", NE: "north-east", E: "east", SE: "south-east", S: "south", SW: "south-west", W: "west", NW: "north-west" };
// A route in one line for the answers: "2.9 km · 36 min." and its warnings. Off the saved streets: direction and distance.
function wayText(w) {
  if (!w) return "";
  if (w.arrived) return `You're at ${homeName()}.`;
  if (w.partial) return `You're outside the streets Beacon saved. ${homeName()[0].toUpperCase() + homeName().slice(1)} is ${dist(w.direction.metres)} to the ${compassWord[w.direction.compass]}. This is a direction, not a full route.`;
  return [`${routeSummary(w.route)}.`, ...warningsFor(w)].join(" ");
}
// What is on a route, from every area known now. Worked out each time it shows, so a new area counts at once.
const warningsFor = (w) => (w?.route && !w.drive ? routeWarnings(w, areasAllNight(city.name), policeZones(w), backName()) : []);
const backName = () => (homeName() === "home" ? "Home" : "Where you started"); // the end of a saved way back
const warningLines = (w) => warningsFor(w).map((x) => `<p class="warn">${icon.warn}<span>${esc(x)}</span></p>`).join("");
let lastGo = null; // the last route to a typed address ({route, fastest, to}), for "Show the route on the map"
let avoiding = null; // corners tapped while marking an area to avoid
const helpPlace = () => (where() ? nearest(here.places, where(), ["police", "hospital"]) || nearest(here.places, where()) : null);
// Desktop layout (../styles.css, "Desktop layout"): from 900 px wide Ask and Scan take over Home's side panel
// while the map stays. Under 900 px they fill the screen, as on the phone.
const wide = matchMedia("(min-width: 900px)");
function panel() {
  const side = wide.matches && app.querySelector(":scope > .sheet, :scope > .side");
  if (!side) return app;
  side.className = "side"; // no longer Home's sheet, so GPS updates don't redraw Home over the chat
  return side;
}
wide.addEventListener("change", () => { if (app.querySelector(":scope > .side")) backHome(); });

// ---------- People: her name, the link, and the people who get her SOS ----------
// The same as the iPhone app's People screen: a person's number shows when she taps them, the form when she taps
// "Add person", and the menu pauses her location or turns the link off.
// What the link really gives on the website: it can only share while it's open, and the last place stays.
const LINK_LINE = "Anyone with your link can see your last saved place. It updates while Beacon is open.";
const PAUSED_LINE = "Location sharing is paused. Your last saved place may still show.";
const personForm = { open: null, adding: false, menu: false, off: false, name: "", phone: "" };
function setup(note = "") {
  const p = personForm;
  const picker = "contacts" in navigator && "select" in navigator.contacts;
  const waiting = alertWaiting(), last = alertsSent()[0];
  const time = (t) => new Date(t).toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
  const status = last && last.status[0].toUpperCase() + last.status.slice(1);
  const alertLine = waiting ? `Waiting for internet: ${waiting}` : last ? `Last alert, ${time(last.at)}: ${last.what}. ${status}.` : "";
  app.innerHTML = `<div class="screen settings people">
    <div class="title-row"><button class="back-inline" id="backtop" aria-label="Back">${icon.back}</button><h1 class="grow">People</h1>
      <button class="drawer-x" id="menu" aria-label="Location sharing and link" aria-expanded="${p.menu}">${icon.more}</button></div>
    ${p.menu ? `<div class="card rows menu"><button id="pause">${paused() ? "Resume location sharing" : "Pause location sharing"}</button>${store.trip ? (p.off
      ? `<div><p class="small">It stops working for everyone, and they stop getting your location and alerts. You can share a new one.</p><div class="two"><button id="linkoff" class="danger">Turn off your link</button><button id="keeplink">Cancel</button></div></div>`
      : `<button id="askoff" class="danger">Turn off your link</button>`) : ""}</div>` : ""}
    <input class="field" id="name" placeholder="Your first name" value="${esc(store.name)}" autocomplete="given-name" aria-label="Your first name">
    <button class="btn" id="sendlink">Share your link</button>
    <p class="small" id="linkline">${paused() ? PAUSED_LINE : LINK_LINE}</p>
    <p class="error" id="error" role="status">${esc(note)}</p>
    ${store.contacts.map((c, i) => `<div class="card person"><button data-open="${i}" aria-expanded="${p.open === i}"><span class="label grow">${esc(c.name)}</span>${icon.down}</button>${p.open === i
      ? `<div class="row-between"><span class="small">${esc(c.phone)}</span><button class="link danger" data-del="${i}" aria-label="Remove ${esc(c.name)}">Remove</button></div>` : ""}</div>`).join("")}
    ${picker ? '<button class="btn quiet" id="pick">Choose from contacts</button>' : ""}
    ${p.adding ? `<form class="stack" id="addform"><input class="field" id="cname" placeholder="Their name, e.g. Mom" value="${esc(p.name)}" autocomplete="off" aria-label="Their name">
      <input class="field" id="cphone" placeholder="Phone with country code, e.g. +972…" value="${esc(p.phone)}" inputmode="tel" autocomplete="off" aria-label="Their phone number">
      <button class="btn quiet">Add</button><button class="link center-self" type="button" id="canceladd">Cancel</button></form>` : '<button class="btn quiet" id="addperson">Add person</button>'}
    ${alertLine ? `<p class="small">${esc(alertLine)}</p>` : ""}
  </div>`;
  const name = $("#name"), keep = () => { store.name = name.value; };
  const again = (changes = {}, text = "") => { keep(); Object.assign(p, changes); setup(text); };
  name.onchange = keep;
  $("#menu").onclick = () => again({ menu: !p.menu, off: false });
  $("#pause")?.addEventListener("click", () => { setPaused(!paused()); again({ menu: false }); });
  $("#askoff")?.addEventListener("click", () => again({ off: true }));
  $("#keeplink")?.addEventListener("click", () => again({ off: false }));
  $("#linkoff")?.addEventListener("click", async (e) => {
    e.currentTarget.disabled = true; e.currentTarget.textContent = "Turning it off…";
    const off = await turnOffLink();
    Object.assign(p, { menu: false, off: false });
    if ($("#linkline")) again({}, off ? "Your link is off." : "Your link is still on. Beacon needs a connection to turn it off.");
  });
  $("#sendlink").onclick = async (e) => {
    keep();
    if (!store.contacts.length) return ($("#error").textContent = "Add someone first.");
    const b = e.currentTarget; b.disabled = true;
    const link = await checkinLink({ city: city.name, country: city.country }).catch(() => null);
    b.disabled = false;
    if (!link) { if ($("#error")) $("#error").textContent = "Beacon needs a connection once to make the link."; return; }
    const text = `${store.name || "I"} added you to Beacon. Open this to see how ${store.name || "I"} ${store.name ? "is" : "am"} any time, and tap "Get alerts on this phone": ${link}`;
    const how = await shareText(text);
    if ($("#error")) $("#error").textContent = how === "copied" ? "Copied. Paste it in a message to them." : how === "failed" ? text : "";
    answer();
  };
  app.querySelectorAll("[data-open]").forEach((b) => (b.onclick = () => again({ open: p.open === +b.dataset.open ? null : +b.dataset.open })));
  app.querySelectorAll("[data-del]").forEach((b) => (b.onclick = () => { store.removeContact(+b.dataset.del); again({ open: null }); }));
  $("#addperson")?.addEventListener("click", () => { again({ adding: true }); $("#cname").focus(); });
  $("#canceladd")?.addEventListener("click", () => again({ adding: false, name: "", phone: "" }));
  $("#addform")?.addEventListener("submit", (e) => {
    e.preventDefault();
    const who = $("#cname").value.trim(), number = $("#cphone").value.trim(), phone = cleanPhone(number);
    if (!who || !phone) return again({ name: who, phone: number }, who ? "Use the full number with country code, like +12025550101." : "Type their name, like Mom.");
    store.addContact(who, phone);
    again({ adding: false, name: "", phone: "" });
  });
  // A number with a country code is added at once; another opens the form so she can add the code.
  $("#pick")?.addEventListener("click", async () => {
    let picked = [];
    try { picked = await navigator.contacts.select(["name", "tel"], { multiple: true }); } catch { return; /* closed */ }
    let form = null;
    for (const c of picked) {
      const numbers = c.tel || [], phone = numbers.map(cleanPhone).find(Boolean), who = (c.name || [])[0] || "";
      if (phone) store.addContact(who || phone, phone); else if (numbers[0]) form ??= { adding: true, name: who, phone: numbers[0] };
    }
    if ($("#linkline")) again(form || {}, form ? "Use the full number with country code, like +12025550101." : "");
  });
  $("#backtop").onclick = () => {
    keep();
    if (!store.contacts.length) return ($("#error").textContent = "Add at least one person to get your SOS.");
    Object.assign(p, { open: null, adding: false, menu: false, off: false, name: "", phone: "" });
    store.setupDone = true; backHome();
  };
}

// ---------- Home: the map, Ask Beacon, the nearest place to get help, Scan, SOS ----------
let map = null;
// look: another city she asked Ask Beacon to show ({ name, country, at }): the map opens there with its areas
// to avoid, for checking a place before she books a hotel in it.
let homeArgs = []; // what Home is showing now, so a redraw (new position, places arriving) keeps the route on the map
const backHome = () => home(...homeArgs); // from People, Scan, SOS...: the route (and its late check) is still there
// New position, places or location turned off. While she navigates Home is never rebuilt: only the warnings change.
function redraw() {
  if (nav) return navWarnings();
  if ($(".sheet")) backHome();
}
let openCard = () => {}; // opens a card over the bar on the Home that is showing now
function home(highlight = null, way = null, look = null) {
  homeArgs = [highlight, way, look];
  stopNav();
  followRoute(way);
  const shown = here.places.find((p) => p.name === highlight) || null;
  const card = shown && where() ? { ...shown, meters: meters(where(), shown) } : helpPlace();
  const areas = look ? lookAreas(look).length : 0;
  const x = (id, label) => `<button class="drawer-x" id="${id}" aria-label="${label}">${icon.close}</button>`;
  const routeHead = (name, line) => `<div class="route-head"><div class="grow"><h2>${esc(name)}</h2>${line ? `<p class="route-line">${esc(line)}</p>` : ""}</div>${x("endroute", "Close the route")}</div>`;
  // What she just asked to see (a city, a route, a place) sits in a card over the bar; otherwise the map is clear.
  const ctx = [
    look ? `<div class="card"><div class="grow"><div class="label">${esc(look.name)}: ${areas || "no"} ${areas === 1 ? "area" : "areas"} to avoid at night</div><p class="small">${areas ? "Tap a red area to see why." : "None named in travel advice or reports. That doesn't mean everywhere is safe."}</p></div><button class="link small" id="unlook">Back to you</button></div>` : "",
    way?.drive ? `<div class="card route-card">${routeHead(`Drive to ${way.drive.name}`, "")}<p class="small">${esc(driveText(way.drive))}</p></div>` : "",
    way && !way.drive && !way.route ? `<div class="card route-card">${routeHead(backName(), "")}<p class="small">${esc(wayText(way))}</p></div>` : "",
    way?.route && !way.drive ? `<div class="card route-card">${routeHead(way.to?.name || backName(), routeSummary(way.route))}<div id="warnings">${warningLines(way)}</div>${way.route.dangerMetres ? `<p class="small">${DANGER_ADVICE}</p>` : ""}<button class="btn" id="navigate">Navigate</button></div>` : "",
    shown && card ? `<div class="card"><i class="dot big" style="background:${KIND_COLOR[card.kind]}"></i><div class="grow"><div class="label">${esc(card.name)} · ${dist(card.meters)}</div><p class="small">${KIND_LABEL[card.kind]} · open 24 hours</p></div>${x("unshow", "Close")}</div>` : "",
  ].join("");
  const placeCard = card ? `<button class="card" id="place"><i class="dot big" style="background:${KIND_COLOR[card.kind]}"></i><div><div class="label">${esc(card.name)} · ${dist(card.meters)}</div><p class="small">${KIND_LABEL[card.kind]} · open 24 hours</p></div></button>`
    : `<div class="card"><p class="small">${!where() ? "Places to get help show up once Beacon knows where you are." : navigator.onLine ? "Looking for police stations and hospitals near you…" : "Go online once to save places near you."}</p></div>`;
  const head = (title) => `<div class="drawer-head"><h2>${title}</h2>${x("closedrawer", "Close")}</div>`;
  const row = (id, label, note = "") => `<button class="card slim" id="${id}"><div class="grow"><div class="label">${esc(label)}</div>${note ? `<p class="small">${esc(note)}</p>` : ""}</div></button>`;
  const stay = savedBooking(), about = (id, name, text, button) => withDetails({ id, about: name, row: button, details: `<p class="small">${text}</p>` });
  // The saved stay's line can be a warning (no hospital near), so it is always in view and that row has no info button.
  const hotelRow = () => (stay ? row("hotel", stay.booking?.hotel || "Add where you're staying", stay.warning?.text) : about("d-stay", "where you're staying", "The nearest hospital and the drive there", row("hotel", "Add where you're staying")));
  // A function per card, so an opened one always shows what is true now.
  const drawers = {
    "": () => (ctx ? `<div class="over">${ctx}</div>` : ""),
    help: () => `<div class="drawer">${head("Help near you")}${placeCard}<div class="two"><button id="ok">${icon.check}I'm OK</button><a href="tel:${police()}">${icon.phone}Police ${police()}</a></div></div>`,
    more: () => `<div class="drawer">${head("More")}${about("d-scan", "Scan", "Check a photo for a scam", row("scan", "Scan"))}${hotelRow()}${row("avoidstart", "Avoid an area")}${showAi ? row("aihome", "AI in Beacon") : ""}</div>`,
    say: (text) => `<div class="drawer say"><p>${esc(text)}</p>${x("closedrawer", "Close")}</div>`,
  };
  app.innerHTML = `
    <div class="mapwrap homemap"><div id="map"></div><div id="navmap"></div>
      <div class="home-top">
        <form class="askbar" id="askform"><img class="logo" src="/icons/mark.svg" alt=""><input id="box" placeholder="Ask Beacon anything" autocomplete="off" enterkeyhint="search" aria-label="A place, an address or a question"><button class="sq" aria-label="Go">${icon.arrow}</button></form>
        <div id="asked"></div>
        ${avoiding ? `<div class="map-tools"><button id="avoid">Tap corner ${avoiding.length + 1} of 4</button><button id="avoidstop">Cancel</button></div>` : ""}
        ${here.at ? "" : `<div class="hint small">${here.denied ? "Turn on location so Beacon knows which city you're in." : "Finding where you are…"}</div>`}
        <div id="areanote"></div>
        <div id="navstrip" class="card" hidden><div id="navwarn"></div><p id="navmsg" class="label" role="status"></p></div>
      </div></div>
    <div class="sheet dock"><div id="drawer"></div><button class="recenter" id="recenter" hidden>${icon.locate}Recenter</button>
      <nav class="dockbar" aria-label="Beacon">
        <div class="navleft"><b id="navbig"></b><span id="navsmall"></span></div>
        <button data-drawer="help">${icon.help}<span>Help</span></button>
        <button id="family">${icon.people}<span>People</span></button>
        <button class="sosfab hold" id="sos" aria-label="Hold for SOS. Sends your alert by itself. With no internet, it waits until you're back online."><span class="sostip"></span><b>SOS</b><small>hold</small></button>
        <button id="gohome">${icon.house}<span>Home</span></button>
        <button data-drawer="more">${icon.more}<span>More</span></button>
        <div class="navright"><button id="navend">End</button></div>
      </nav>
    </div>`;
  holdButton($("#sos"), sosNow); // first: nothing below can stop SOS from working
  drawMap(shown, way, look);
  // One card at a time over the bar: Help, More, a short message, or the card for what the map is showing.
  // Tapping the same tab closes it. Opening Help or More closes the answer under the Ask bar, and the reverse.
  const open = openCard = (kind, text = "") => {
    const el = $("#drawer");
    if (!el || nav) return;
    if (kind) closeAsked();
    el.dataset.kind = kind; el.innerHTML = drawers[kind](text);
    app.querySelectorAll("[data-drawer]").forEach((b) => b.classList.toggle("on", b.dataset.drawer === kind));
    syncPlanning();
    $("#closedrawer")?.addEventListener("click", () => open(""));
    $("#unlook")?.addEventListener("click", () => home());
    $("#unshow")?.addEventListener("click", () => home(null, way));
    $("#endroute")?.addEventListener("click", () => home(shown ? highlight : null));
    $("#navigate")?.addEventListener("click", () => startNav(way));
    $("#place")?.addEventListener("click", () => home(card.name, way));
    $("#ok")?.addEventListener("click", async (e) => {
      const b = e.currentTarget;
      b.disabled = true; b.textContent = "Sending…";
      const r = await sendAlert("ok", { lat: here.at?.lat, lng: here.at?.lng });
      b.textContent = r.status === "offline" ? "Not sent: no connection" : r.count ? `Sent to ${r.count}` : "Not sent: no one has alerts on";
      b.disabled = false;
    });
    $("#scan")?.addEventListener("click", openScan);
    $("#aihome")?.addEventListener("click", () => aiScreen(app, { back: backHome, backIcon: icon.back }));
    $("#hotel")?.addEventListener("click", () => openStay());
    $("#avoidstart")?.addEventListener("click", () => { avoiding = []; backHome(); });
  };
  open("");
  // What she last asked stays under the Ask bar until she closes it, unless the map is showing something she picked.
  if (thinking || (answerOpen && !ctx)) showAnswer();
  app.querySelectorAll("[data-drawer]").forEach((b) => (b.onclick = () => open($("#drawer").dataset.kind === b.dataset.drawer ? "" : b.dataset.drawer)));
  $("#avoidstop")?.addEventListener("click", () => { avoiding = null; backHome(); });
  // The bar on top is a maps search and Ask Beacon in one: places show up under it as she types; Enter routes there
  // or answers the question in a card under the bar (never a separate chat screen).
  const box = $("#box");
  let typed = 0;
  $("#askform").onsubmit = (e) => { e.preventDefault(); typed++; const text = box.value; box.value = ""; box.blur(); send(text); };
  box.addEventListener("focus", () => { if (!box.value && !thinking) startCard(); });
  box.addEventListener("input", () => {
    const mine = ++typed, text = box.value.trim();
    if (text.length < 3) return startCard();
    setTimeout(async () => { if (mine !== typed || !box.isConnected) return; const found = await suggest(text, where(), { within: 30000 }); if (mine === typed && $("#box")?.value.trim() === text) suggestCard(found); }, PAUSE_MS);
  });
  $("#gohome").onclick = goHome;
  $("#family").onclick = () => setup();
  if (going) open("say", going);
  areaNote();
}
let going = ""; // what the house is doing now ("Working out the way to…"), so a second tap waits and a redraw keeps it
let finding = false; // a place she asked for is being looked up
// While another route is being worked out it would take this one's place: the house and Navigate wait for it.
function syncPlanning() {
  const busy = !!going || finding, house = $("#gohome"), start = $("#navigate");
  if (house) house.disabled = busy;
  if (start) { start.disabled = busy; start.textContent = busy ? "Finding the new way…" : "Navigate"; }
}
// Where she's staying: the saved place (with "Change address"), or the form when there is none or ask is true.
function openStay(ask = false) { bookingScreen(app, { back: backHome, backIcon: icon.back, ask, near: where }); }
// One tap on the house: the walk to where she's staying, around the areas to avoid. No exact address yet: ask for it.
async function goHome() {
  if (going || finding || nav) return;
  const at = here.at, tap = houseTap(savedBooking(), at && [at.lat, at.lng]);
  if (tap.ask) return openStay(true);
  if (tap.say) return openCard("say", tap.say);
  going = `Working out the way to ${tap.go.name}, around the areas to avoid…`;
  openCard("say", going);
  syncPlanning();
  let go = null;
  try { go = await routeTo({ from: [at.lat, at.lng], place: tap.go, city: city.name, countryCode: city.countryCode }); } catch { go = { error: "streets" }; }
  going = "";
  syncPlanning();
  // Nothing found or saved: the way back saved with a trip, only when that trip's home is this same address.
  const trip = go.error ? savedTrip() : null;
  if (trip?.homeIsHotel && meters({ lat: trip.home[0], lng: trip.home[1] }, { lat: tap.go.at[0], lng: tap.go.at[1] }) < THERE_M) {
    const back = wayBack([at.lat, at.lng]);
    if (back?.route) go = { ...back, to: tap.go };
  }
  if (go.error) return openCard("say", noWay(go.error, tap.go.name));
  lastGo = go;
  showRoute(go);
}
const noWay = (error, name) => (error === "streets" ? "The map servers are busy. Try again in a minute."
  : error === "unsaved" ? "The streets for this walk aren't saved yet. With internet, Beacon saves the streets around you and where you're staying while it's open."
  : `I couldn't find a walking route to ${name}.`);
// A new route goes straight on the map. Never over another screen she has opened meanwhile (an SOS!): then it shows
// when she comes back. And never over the route she is walking: that one only ends when she ends it.
function showRoute(go) {
  if (nav) return;
  if ($("#drawer")) home(null, go); else homeArgs = [null, go, null];
}

// The scan check, with the scams saved for the city you're in (and whether they're being updated).
function scanStatus() {
  if (city.researching) return `Looking up the latest reports for ${city.name}…`;
  const at = savedAt();
  const day = new Date(at).toLocaleDateString([], { month: "short", day: "numeric" });
  if (!at) return "Saved on this phone. Works with no signal.";
  return fromMemory() ? `Some added ${day} from what AI knows, not checked. Works with no signal.` : `Updated from the web ${day}. Works with no signal.`;
}
function openScan() {
  scanScreen(panel(), { back: backHome, backIcon: icon.back, city: city.name, scams: scamsHere(), status: scanStatus() });
}

// The street map (OpenStreetMap through Leaflet): you as a green dot, places to get help, and a yellow ring
// that blinks around a recommended place (`shown`) and then stays until you tap the map.
// The areas of a city she is only looking at: the ones within 20 km of it (a name the map search put elsewhere stays out).
const lookAreas = (look) => areasAllNight(look.name).filter((a) => meters({ lat: look.at[0], lng: look.at[1] }, { lat: a.ring[0][0], lng: a.ring[0][1] }) < 20000);
function drawMap(shown, way = null, look = null) {
  if (!window.L) { $("#map").innerHTML = '<p class="small" style="padding:16px">The map needs a connection. Everything else works offline.</p>'; return; }
  map?.remove();
  const at = where();
  map = L.map($("#map"), { zoomControl: false, attributionControl: true, minZoom: 3, maxZoom: 19, bounceAtZoomLimits: false, maxBounds: [[-85, -36000], [85, 36000]], maxBoundsViscosity: 1 }); // never past the poles: zooming in from there landed in the Arctic Ocean
  // Zoomed far out the street map becomes a globe (basemap.js). Beacon's own drawings are flat, so they hide there.
  map.on("zoomend", () => map.getContainer().classList.toggle("globe-view", map.getZoom() < GLOBE_BELOW));
  map.attributionControl.setPrefix(false); // no "Leaflet" and flag before the map credit; the data credit stays
  // The map credit waits behind a small "i" button (tap to show, tap again to hide), so the map stays clean.
  const credit = map.attributionControl.getContainer();
  credit.hidden = true;
  const CreditButton = L.Control.extend({ onAdd() {
    const b = L.DomUtil.create("button", "creditbtn");
    Object.assign(b, { type: "button", textContent: "i" });
    b.setAttribute("aria-label", "Map credits"); b.setAttribute("aria-expanded", "false");
    L.DomEvent.disableClickPropagation(b);
    b.onclick = () => { credit.hidden = !credit.hidden; b.setAttribute("aria-expanded", String(!credit.hidden)); };
    return b;
  } });
  new CreditButton({ position: "bottomleft" }).addTo(map);
  // While the map zooms, the dot must not glide (it would drift behind the map), so the glide pauses.
  map.on("zoomstart", () => map.getContainer().classList.add("no-glide"));
  map.on("zoomend", () => setTimeout(() => map?.getContainer().classList.remove("no-glide"), 80));
  // Double tap: zoomed out, it flies back to where she is, at street level; close in, it zooms one step as usual.
  // Tap a place drawn on the map (a shop, a restaurant, a station): the walking route to it, around the red areas.
  // Waits a moment, so the first tap of a double tap doesn't start a route.
  let tapTimer = null;
  map.on("click", (e) => {
    clearTimeout(tapTimer);
    closeSuggestions();
    if (avoiding || look || nav) return;
    tapTimer = setTimeout(() => { const place = placeAt(map, e.containerPoint); if (place && !thinking && !nav && $("#map")) send(place.name, place); }, 280);
  });
  map.doubleClickZoom.disable();
  // Double tap. A phone doesn't reliably send the browser's own "double click" for two taps, so Beacon also counts
  // the taps itself: two quick touches of one finger, close together. Either way the action runs once.
  let lastDouble = 0;
  const doubleTap = (latlng) => {
    clearTimeout(tapTimer);
    if (avoiding || Date.now() - lastDouble < 500) return;
    lastDouble = Date.now();
    const at = where(), z = map.getZoom();
    if (z < 13 && at) map.setView([at.lat, at.lng], 16, { animate: z >= GLOBE_BELOW });
    else map.setZoomAround(latlng, Math.min(19, Math.round(z) + 1));
  };
  map.on("dblclick", (e) => doubleTap(e.latlng));
  let tapAt = 0, tapXY = null, moved = false;
  const box = map.getContainer();
  box.addEventListener("touchstart", (e) => { moved = e.touches.length > 1; }, { passive: true });
  box.addEventListener("touchmove", () => { moved = true; }, { passive: true });
  box.addEventListener("touchend", (e) => {
    if (moved || e.touches.length || e.changedTouches.length !== 1 || e.target.closest?.(".leaflet-control, .leaflet-marker-icon, .leaflet-popup")) { tapAt = 0; return; }
    const t = e.changedTouches[0], now = Date.now();
    if (tapXY && now - tapAt < 350 && Math.hypot(t.clientX - tapXY[0], t.clientY - tapXY[1]) < 40) {
      tapAt = 0;
      const r = box.getBoundingClientRect();
      doubleTap(map.containerPointToLatLng([t.clientX - r.left, t.clientY - r.top]));
    } else { tapAt = now; tapXY = [t.clientX, t.clientY]; }
  }, { passive: true });
  L.control.zoom({ position: "bottomright" }).addTo(map); // shown on desktop only (live.css)
  new ResizeObserver(() => map?.invalidateSize()).observe($("#map")); // the layout changes size at 900 px
  if (!at) map.setView([25, 0], 3); // no position yet: the world, until the phone says where you are
  else map.setView(shown ? [(at.lat + shown.lat) / 2, (at.lng + shown.lng) / 2] : [at.lat, at.lng], 16);
  addBaseMap(map); // David's map colors from OpenFreeMap vector tiles; CARTO's pictures if that can't load (basemap.js)
  // Places as small round badges (police, hospital, 24-hour pharmacy) with the name to the right in the badge's
  // color, like the onboarding art; a name shows only where it doesn't run into another badge or name (nameBadges).
  const badges = [];
  for (const p of oneEach(here.places)) {
    if (!p.open24h) continue;
    const m = L.marker([p.lat, p.lng], { icon: L.divIcon({ className: `place-badge ${p.kind}`, html: `<i>${BADGE[p.kind] || ""}</i><b>${esc(p.name)}</b>`, iconSize: [24, 24] }), keyboard: false })
      .bindTooltip(esc(p.name)).addTo(map) // OSM names are outside data: escaped
      .on("click", () => { if (!avoiding && !thinking && !nav) send(p.name, { name: p.name, at: [p.lat, p.lng] }); }); // tap a badge: the way there
    badges.push({ p, m });
  }
  if (shown) {
    L.circleMarker([shown.lat, shown.lng], { radius: 20, className: "go-here" }).addTo(map);
    if (!avoiding) map.once("click", () => { if (!nav) home(null, way); });
  }
  const trip = savedTrip(), hotel = savedHotel() || (trip?.homeIsHotel ? trip.home : null);
  drawExtras(map, { way, home: hotel, places: here.places, at: here.at });
  if (way?.to) L.marker(way.to.at, { icon: L.divIcon({ className: "dest-pin", html: "<i></i>", iconSize: [22, 22] }), keyboard: false }).bindTooltip(esc(way.to.name)).addTo(map);
  zoneWay = way; redrawZones();
  if (way?.route) map.fitBounds(L.latLngBounds(way.route.path), wide.matches ? { padding: [60, 60] } : { paddingTopLeft: [28, 110], paddingBottomRight: [28, 300] }); // clear of the Ask bar and the card
  if (look) {
    const areas = lookAreas(look), box = L.latLngBounds(areas.flatMap((a) => a.ring));
    drawAreas(map, areas);
    if (box.isValid()) map.fitBounds(box.pad(0.25), { maxZoom: 14 }); else map.setView(look.at, 12);
  }
  if (avoiding) map.on("click", (e) => {
    avoiding.push([e.latlng.lat, e.latlng.lng]);
    if (avoiding.length < 4) { $("#avoid").textContent = `Tap corner ${avoiding.length + 1} of 4`; L.circleMarker(e.latlng, { radius: 4, color: "#E5484D" }).addTo(map); return; }
    addMyArea(avoiding); avoiding = null; home(null, way || (savedTrip() && here.at ? wayBack(herAt()) : null));
  });
  me = here.at ? L.marker([here.at.lat, here.at.lng], { icon: meIcon(), interactive: false, keyboard: false, zIndexOffset: 1000 }).addTo(map) : null;
  nameBadges(map, badges);
  map.on("zoomend", () => nameBadges(map, badges));
}
// Shows place names, closest places first, only where the name's box overlaps no badge, no other name and not you.
// Zoomed out, only the closest few of each kind show, as in the Figma map (no pile of pins); none at city scale.
function nameBadges(map, badges) {
  const size = map.getSize(), at = where(), taken = [], z = map.getZoom();
  const keep = new Set(z >= 16 ? badges.map((b) => b.p) : nearestPerKind(badges.map((b) => b.p), at, z >= 14 ? 4 : z >= 12 ? 2 : 0));
  for (const b of badges) { const el = b.m.getElement(); if (el) el.style.display = keep.has(b.p) ? "" : "none"; }
  const all = badges.filter((b) => keep.has(b.p)).map((b) => ({ ...b, pt: map.latLngToContainerPoint([b.p.lat, b.p.lng]) }));
  for (const { pt } of all) taken.push([pt.x - 13, pt.y - 13, pt.x + 13, pt.y + 13]);
  if (at) { const u = map.latLngToContainerPoint([at.lat, at.lng]); taken.push([u.x - 20, u.y - 20, u.x + 20, u.y + 20]); all.sort((a, b) => meters(at, a.p) - meters(at, b.p)); }
  const free = (box) => box[0] > 0 && box[2] < size.x && !taken.some((t) => t[0] < box[2] && box[0] < t[2] && t[1] < box[3] && box[1] < t[3]);
  for (const { p, m, pt } of all) {
    const w = Math.min(150, p.name.length * 6.2) + 2, right = [pt.x + 15, pt.y - 8, pt.x + 15 + w, pt.y + 8], left = [pt.x - 15 - w, pt.y - 8, pt.x - 15, pt.y + 8];
    const box = pt.y > 8 && pt.y < size.y - 8 ? [right, left].find(free) : null; // to the right, as in the art; to the left at the screen's edge
    if (box) taken.push(box);
    m.getElement()?.classList.toggle("named", !!box);
    m.getElement()?.classList.toggle("left", box === left);
  }
}
// You: the onboarding art's green circle, with a white arrow pointing where you're walking (the phone's heading,
// or your last two positions), or a white dot while standing still or when the direction isn't known.
let me = null;
// Which way the arrow points: where the phone itself points when its compass is on (as in a maps app),
// else the direction she is walking. shownDeg keeps counting past 360 so the arrow turns the short way round.
const ARROW = '<svg viewBox="0 0 34 34"><path d="M17 8.5 L24 25 L17 21 L10 25 Z"/></svg>';
const facing = () => here.compass ?? here.heading ?? null;
let shownDeg = 0;
const meIcon = () => { shownDeg = facing() ?? 0; return L.divIcon({ className: "me-dot", iconSize: [34, 34],
  html: ARROW.replace("<svg ", `<svg style="transform:rotate(${Math.round(shownDeg)}deg)" `) }); }; // always an arrow: up (north) until a direction is known
// The dot glides to each new position (CSS) and only its arrow turns; the marker is never rebuilt, so nothing jumps.
function moveMe() { if (me && here.at && map?.hasLayer(me)) { me.setLatLng([here.at.lat, here.at.lng]); turnMe(); } }
function turnMe() {
  const el = me?.getElement(), h = facing();
  if (!el) return;
  if (h == null) return; // no direction yet: the arrow keeps pointing where it last did
  let svg = el.querySelector("svg");
  if (!svg) { el.innerHTML = ARROW; svg = el.querySelector("svg"); shownDeg = h; }
  shownDeg += ((h - shownDeg + 540) % 360) - 180;
  svg.style.transform = `rotate(${shownDeg.toFixed(1)}deg)`;
}
// The phone's compass. An iPhone asks her once ("motion and orientation"), and only after a tap, so this
// starts on her first tap on Home. Without it (desktop, or she says no) the arrow follows her walking direction.
let compassAsked = false;
const facingState = {};
function startCompass() {
  const D = window.DeviceOrientationEvent;
  if (compassAsked || !D || !app.querySelector(".dock")) return;
  compassAsked = true;
  const on = (e) => {
    const h = facingFrom(e, facingState); // flat: the compass; held upright: where the back of the phone points
    if (h == null || (here.compass != null && Math.abs(h - here.compass) < 1)) return;
    here.compass = h; turnMe(); if (nav?.view) followMe();
  };
  const listen = () => { addEventListener("deviceorientationabsolute", on); addEventListener("deviceorientation", on); };
  if (typeof D.requestPermission === "function") D.requestPermission().then((r) => { if (r === "granted") listen(); }).catch(() => {});
  else listen();
}
document.addEventListener("click", startCompass);
function headingFrom(pos, before) {
  const { heading, speed } = pos.coords;
  if (speed != null && speed < 0.5) return null; // standing still
  if (heading != null && !Number.isNaN(heading)) return heading;
  if (!before || meters(before, here.at) < 8) return here.heading ?? null; // GPS jitter: keep the last direction
  const r = Math.PI / 180, y = Math.sin((here.at.lng - before.lng) * r) * Math.cos(here.at.lat * r);
  const x = Math.cos(before.lat * r) * Math.sin(here.at.lat * r) - Math.sin(before.lat * r) * Math.cos(here.at.lat * r) * Math.cos((here.at.lng - before.lng) * r);
  return (Math.atan2(y, x) / r + 360) % 360;
}

// The drive to the nearest hospital, saved for no signal (OpenStreetMap car router). Once per 1.5 km move, online only.
async function keepHospitalDrive() {
  const d = savedHospitalDrive();
  if (!here.at || !navigator.onLine || (d && meters({ lat: d.from[0], lng: d.from[1] }, here.at) < 1500)) return;
  // (if the router is down nothing is saved, and driveHere() keeps ignoring any drive worked out elsewhere)
  const near = here.places.filter((p) => p.kind === "hospital").map((p) => ({ ...p, airM: meters(here.at, p) })).sort((a, b) => a.airM - b.airM);
  const list = near.length ? near : await hospitalsAround(here.at, 30000);
  if (list?.length) await saveHospitalDrive(here.at, list);
}
const hospitalLine = () => { const d = driveHere(); return d ? `The nearest hospital is ${driveText(d)}; the drive is saved on this phone.` : ""; };

// Follows your position. The first fix (and any move of more than 1.5 km) loads places to get help around you.
let watching = false;
function watchGps() {
  if (!navigator.geolocation || watching) return;
  watching = true;
  navigator.geolocation.watchPosition(async (pos) => {
    const first = !here.at, before = here.at;
    here.at = { lat: pos.coords.latitude, lng: pos.coords.longitude }; here.accuracy = pos.coords.accuracy ?? null; here.denied = false;
    here.fixAt = Date.now(); here.heading = headingFrom(pos, before); moveMe(); updateNav();
    recordTrail(here.at); watchAlerts();
    if (first || meters(before, here.at) > 20000) arriveAt(here.at, refreshScan).then(keepZones); // landed somewhere new: work out the city, research its scams
    else keepZones();
    if (first) redraw(); // the map jumps to you at once, without waiting for places (Overpass can be slow)
    if (first || !saved() || meters(saved().center, here.at) > 1500) { here.places = await placesAround(here.at); keepHospitalDrive(); }
    if (first) redraw(); // redraw Home once more with the places; later moves only move your dot (moveMe)
  }, (err) => { if (err.code === 1) { here.denied = true; redraw(); } }, { enableHighAccuracy: true, maximumAge: 15000 });
  // While she stands still watchPosition goes silent, so "hasn't moved" needs a look of its own; so does being late.
  setInterval(() => {
    checkLate();
    navigator.geolocation.getCurrentPosition((pos) => {
      here.at = { lat: pos.coords.latitude, lng: pos.coords.longitude }; here.accuracy = pos.coords.accuracy ?? null; here.denied = false; // she may have turned location back on
      here.fixAt = Date.now(); moveMe(); updateNav();
      recordTrail(here.at); watchAlerts();
    }, () => {}, { enableHighAccuracy: true, maximumAge: 10000, timeout: 20000 });
  }, 30000);
}

// Red zones from police data (unsafezones.js), drawn only within a 30-minute walk of her or on her saved routes.
// Fetched once per ~2 km while online; redrawn when she has moved 200 m. Walking into one alerts her people.
let zoneLayer = null, zonesAt = null, zoneWay = null;
// way: the walk whose end counts too. It can be further away than the zones around her reach.
function policeZones(way = homeArgs[1]) {
  const at = where(), trip = savedTrip(), seen = new Set();
  const pts = [at && [at.lat, at.lng], trip?.home, trip?.place?.at, endOf(way)].filter(Boolean);
  return pts.flatMap((p) => zonesAround(p)).filter((z) => !seen.has(z.id) && seen.add(z.id));
}
function shownAreas() {
  const at = where(), trip = savedTrip();
  const lines = [trip?.there?.path, trip?.back?.path, zoneWay?.route?.path].filter(Boolean);
  // Every area of the night, at any hour: she plans her evening by day, so the map shows them all day.
  // Walking into any of them alerts her people (watchAlerts).
  return [...areasAllNight(city.name), ...zonesToShow(policeZones(), at && [at.lat, at.lng], { graph: tripGraph(), lines })];
}
addEventListener("beacon-areas", () => redrawZones()); // new areas researched for this city
let drawn = []; // the areas on the map now (working them out takes a moment, so not for every position)
function redrawZones() {
  drawn = shownAreas();
  if (map && window.L && $("#map")) { zoneLayer?.remove(); zoneLayer = drawAreas(map, drawn); zonesAt = where(); }
  showWarnings(); areaNote();
}
function keepZones() {
  const at = where();
  if (!at) return;
  if (!zonesAt || meters(zonesAt, at) > 200) redrawZones();
  // Only around where she really is, never the last visit's spot.
  if (here.at) saveStreets([[at.lat, at.lng], exactStay(savedBooking())?.at].filter(Boolean));
  for (const p of [[at.lat, at.lng], endOf(homeArgs[1])].filter(Boolean)) loadZones(p, city.countryCode).then((fresh) => { if (fresh) { rerouteTrip(); redrawZones(); } });
}
// The route card's warnings (or the ones shown while she navigates), with the areas known now.
function showWarnings() { if (nav) navWarnings(); else if ($("#warnings")) $("#warnings").innerHTML = warningLines(homeArgs[1]); }

// Alerts her people by itself (js/alerts.js): walked into a red area, stopped for 5+ minutes, or late on a walk.
let insideAreas = new Set(), alertedStop = null, route = null;
const lastDanger = {};
function watchAlerts() {
  if (!here.at || !store.contacts.length) return;
  const at = [here.at.lat, here.at.lng], now = Date.now();
  const d = dangerAlerts(at, shownAreas(), insideAreas, lastDanger, now);
  insideAreas = d.inside;
  for (const place of d.alert) sendAlert("danger", { place, lat: here.at.lat, lng: here.at.lng, police: police() });
  if (alertedStop && meters(alertedStop, here.at) > 60) alertedStop = null; // she moved on: a new stop counts
  const minutes = stoppedMinutes(trail(), now);
  if (shouldAlertStill({ at, home: inThisCity(quietStay(savedBooking())), minutes, alertedThisStop: !!alertedStop })) {
    alertedStop = { ...here.at };
    sendAlert("still", { minutes, lat: here.at.lat, lng: here.at.lng, police: police() });
  }
  checkLate();
}
// The walk Home is showing. A new place starts the time; the same walk worked out again keeps it; no walk ends it.
function followRoute(way) {
  const path = way && !way.drive ? way.route?.path : null, to = path?.[path.length - 1];
  if (!to) { route = null; return; }
  if (route?.way === way) return; // the same walk drawn again: its time never restarts, also once it's over
  if (route && !route.done && Math.abs(route.to[0] - to[0]) < 0.0005 && Math.abs(route.to[1] - to[1]) < 0.0005) { route.way = way; return; }
  route = watchRoute({ name: way.to?.name || "where she's staying", to, minutes: way.route.minutes || 0, from: here.at && [here.at.lat, here.at.lng], now: Date.now() });
  route.way = way;
}
function checkLate() {
  if (!store.contacts.length || !routeIsLate(route, here.at && [here.at.lat, here.at.lng], Date.now(), here.accuracy)) return;
  sendAlert("late", { place: route.name, lat: here.at?.lat, lng: here.at?.lng, police: police() });
}

// Under the Ask bar: the red zone she is in or near now (as on the iPhone), or what the map's red areas are. Only its
// own box changes, so it can follow every new position.
const NEAR_ZONE_M = 300;
let zoneOpen = false;
function areaNote() {
  const el = $("#areanote"), at = here.at && [here.at.lat, here.at.lng], look = homeArgs[2];
  if (!el) return;
  const near = at && !look ? areasNow(city.name).map((a) => ({ a, m: Math.round(metresToEdge(at, a)) })).filter((x) => x.m <= NEAR_ZONE_M).sort((x, y) => x.m - y.m)[0] : null;
  const why = (a) => { const help = helpPlace(); return [a.why, help ? `Go to: ${help.name}, ${dist(help.meters)} away, open 24 hours.` : ""].filter(Boolean).join(" "); };
  const hour = (h) => `${h % 12 || 12} ${h % 24 < 12 ? "AM" : "PM"}`;
  let html = "";
  if (near) {
    const { a, m } = near, hours = a.fromHour != null && a.toHour != null && a.fromHour !== a.toHour && !(a.fromHour === 0 && a.toHour === 24) ? ` · risky from ${hour(a.fromHour)} to ${hour(a.toHour)}` : "";
    html = `<div class="card">${withDetails({ id: "zonewhy", about: "this red zone", tapRow: true, open: zoneOpen, details: why(a) && `<p class="small why">${esc(why(a))}</p>`,
      row: `<span class="bang">!</span><span class="grow"><span class="label">${m === 0 ? "You're in a red zone" : `Red zone in ${m} m`}</span><span class="small">${esc(a.name + hours)}</span></span>` })}</div>`;
  } else if (!look && !homeArgs[1] && !nav && window.L) {
    const kinds = [drawn.some((a) => a.origin !== "Police data") && "Avoid at night", drawn.some((a) => a.origin === "Police data") && "Police data"].filter(Boolean);
    if (kinds.length) html = `<div class="legend">${kinds.map((k) => `<span><i></i>${k}</span>`).join("")}</div>`;
  }
  // A tap shows why, and where to go instead. In the same box, so it also works while she navigates. Kept open when
  // Home is drawn again.
  if (redrawBox(el, html)) el.querySelector(".details-row")?.addEventListener("click", (e) => { zoneOpen = e.currentTarget.getAttribute("aria-expanded") === "true"; });
}

// ---------- Navigate: the walking map (the same as the iPhone app's) ----------
// The map close in and following her, the route and the red areas still drawn. Home's bar says how far is left and
// has End instead of its tabs, with SOS in its usual place; the warnings stay on top. No turns and no street names.
// It never changes the route, so the late check's time never restarts; End closes the route, as the card's X does.
// Home itself is not rebuilt: a class hides the rest, so an SOS hold isn't lost when the bar changes.
// The Leaflet map follows her, north up. Where it can, a tilted map that turns the way she faces lies over it
// (navview.js); if that can't load or fails, the Leaflet map is simply what she sees.
let nav = null;
const NAV_ZOOM = 18, lessMotion = matchMedia("(prefers-reduced-motion: reduce)");
const herAt = () => here.at && [here.at.lat, here.at.lng];
function startNav(way) {
  const box = $("#navstrip");
  if (nav || going || finding || !box || !way?.route || way.drive) return; // a route being worked out would take this one's place
  openCard(""); closeAsked();
  const to = way.to?.at || way.route.path[way.route.path.length - 1];
  const n = nav = { way, to, name: way.to?.name || backName(), minutes: way.route.minutes || 0, startedAt: Date.now(), arrived: false, follow: true, box, view: null, locks: [], timer: 0 };
  $(".homemap").classList.add("navigating"); $(".dock").classList.add("navigating");
  $("#navend").onclick = () => home();
  $("#recenter").onclick = () => { n.follow = true; $("#recenter").hidden = true; followMe(true); };
  // Only her own move stops the map from following her (never Beacon's).
  const free = () => { if (nav === n && n.follow) { n.follow = false; $("#recenter").hidden = false; } };
  if (map) {
    map.on("dragstart", free);
    const el = map.getContainer();
    el.addEventListener("wheel", free, { passive: true }); el.addEventListener("dblclick", free);
    el.addEventListener("touchstart", (e) => { if (e.touches.length > 1) free(); }, { passive: true });
  }
  n.timer = setInterval(updateNav, 10000); // notices when the GPS goes quiet, and when the screen may turn off
  keepAwake(n);
  navWarnings(); updateNav(); followMe(true);
  openNavView($("#navmap"), { at: herAt(), facing: facing(), line: way.route.path, to, areas: drawn, northUp: lessMotion.matches, onFree: free,
    onGone: () => { n.view = null; if (nav === n) followMe(true); } })
    .then((view) => { if (nav !== n) return view?.remove(); n.view = view; followMe(true); })
    .catch(() => {});
}
// Every way out of the walking map ends here, at once: End, SOS, or any other screen.
function stopNav() {
  const n = nav;
  if (!n) return;
  nav = null;
  clearInterval(n.timer);
  screenOff(n);
  try { n.view?.remove(); } catch { /* already gone */ }
}
new MutationObserver(() => { if (nav && !nav.box.isConnected) stopNav(); }).observe(app, { childList: true });
// Keeps the screen on while she walks, with an end time (screenOnFor). The browser lets go of it whenever the page is
// hidden, so it asks again when she comes back.
const mayStayOn = (n) => nav === n && screenOnFor(n, Date.now()) > 0;
async function keepAwake(n) {
  if (!mayStayOn(n)) return;
  try {
    const lock = await navigator.wakeLock?.request("screen");
    if (!lock) return;
    n.locks.push(lock);
    if (!mayStayOn(n)) screenOff(n); // she tapped End meanwhile
  } catch { /* not allowed (low battery, an older phone): the screen dims as usual */ }
}
function screenOff(n) { for (const lock of n.locks.splice(0)) lock.release().catch(() => {}); }
document.addEventListener("visibilitychange", () => { if (nav && document.visibilityState === "visible") keepAwake(nav); });
// The camera on her: the tilted map when it is up, else Home's own. close: also back to the walking zoom.
function followMe(close = false) {
  const at = herAt();
  if (!nav || !at) return;
  if (nav.view) return nav.view.follow(at, navShot(nav.way.route.path, at, facing(), lessMotion.matches), facing(), nav.follow, close);
  if (!map || !nav.follow) return;
  const zoom = NAV_ZOOM - Math.ceil(navShot(nav.way.route.path, at, null).out); // off the line: further out, so it stays in view
  if (close || zoom !== nav.zoom) { nav.zoom = zoom; map.setView(at, zoom, { animate: false }); } else map.panTo(at, { animate: !lessMotion.matches });
}
function navWarnings() {
  if (!nav || !$("#navwarn")) return;
  $("#navwarn").innerHTML = warningLines(nav.way);
  $("#navstrip").hidden = !$("#navwarn").innerHTML && !$("#navmsg").textContent;
  nav.view?.setAreas(drawn);
}
function updateNav() {
  areaNote();
  if (!nav || !$("#navbig")) return;
  const at = herAt(), fix = at && { at, accuracy: here.accuracy ?? null, time: here.fixAt ?? 0 };
  if (hasArrived(fix, nav.to, nav.startedAt)) nav.arrived = true; // stays true: only a tap closes the walk
  if (!mayStayOn(nav)) screenOff(nav);
  const s = navStatus({ fix, path: nav.way.route.path, now: Date.now(), denied: here.denied, arrived: nav.arrived });
  const put = (id, text) => { if ($(id).textContent !== text) $(id).textContent = text; };
  put("#navbig", s.left || nav.name); put("#navsmall", s.minutes || ""); put("#navmsg", s.message || ""); put("#navend", nav.arrived ? "Done" : "End");
  $("#navbig").classList.toggle("name", !s.left);
  $("#navstrip").hidden = !$("#navwarn").innerHTML && !s.message;
  followMe();
}

// ---------- Ask Beacon: answers from what's saved (numbers, nearby places, reported scams) ----------
function facts() {
  const near = where() ? ["police", "hospital", "pharmacy"].map((k) => nearest(here.places, where(), [k])).filter(Boolean) : [];
  const n = numbers();
  return `Where: ${city.name ? `${city.name}, ${city.country}` : "not known yet"}.
Emergency: police ${n.police}, ambulance ${n.ambulance}.${n.known ? "" : " (112 works from most mobile phones; this country's own numbers aren't saved.)"}
${hospitalLine() ? `Drive to the nearest hospital: ${hospitalLine()}\n` : ""}Closest places to get help:
${near.map((p) => `- ${p.name} (${KIND_LABEL[p.kind]}), ${dist(p.meters)} away, open 24 hours`).join("\n") || "- (none saved yet)"}
Areas to avoid at night here:
${areasToAvoid().map((l) => `- ${l}`).join("\n") || "- (none saved for this city)"}
Scams travelers report here:
${scamsHere().map((s) => `- ${s.title} (${s.where}): ${s.whatHappens || ""} ${s.whatToDo}`).join("\n")}`;
}
const areasToAvoid = () => areaLines(areasAllNight(city.name), where() && [where().lat, where().lng]);

function plainAnswer(question) {
  const q = question.toLowerCase(), place = helpPlace();
  const pharmacy = where() && nearest(here.places, where(), ["pharmacy"]), hospital = where() && nearest(here.places, where(), ["hospital"]);
  const n = numbers();
  // "Which areas should I avoid?" (a question about areas, not "I'm scared"): the saved list.
  if (/\barea|neighbou?rhood|avoid|where not|safe (here|around|to walk)/.test(q) && !/follow|scared|\bi'?m\b|\bi am\b/.test(q)) return areasToAvoid().length ? `Areas to avoid at night: ${areasToAvoid().join("; ")}. They are marked on the map, and Beacon's routes go around them.` : "I have no areas to avoid saved for this city. Stay on busy, lit streets at night.";
  if (/follow|unsafe|scared|danger/.test(q)) return `Go into a busy shop, hotel lobby or restaurant now and stay where people are.${place ? ` ${place.name} is ${dist(place.meters)} away.` : ""} If you're in danger, call ${n.police}.`;
  if (/hurt|hospital|doctor|bleed|sick/.test(q)) return `If it's serious, call ${n.ambulance} for an ambulance now.${driveHere() ? ` ${hospitalLine()}` : hospital ? ` The nearest hospital is ${hospital.name}, ${dist(hospital.meters)} away.` : ""}`;
  if (/pharmac|medicine|drug ?store/.test(q)) return pharmacy ? `${pharmacy.name} is ${dist(pharmacy.meters)} away and open 24 hours.` : "I don't have a 24-hour pharmacy saved near you.";
  const scam = judge({ kind: "Other", text: q }, scamsHere());
  if (scam.warning) return `${scam.warning.title} is a known scam (${scam.warning.where}). ${scam.whatToDo}`;
  if (recommends(question)) return place ? `${place.name} is ${dist(place.meters)} away and open 24 hours. Walk there on a busy, lit street. In an emergency, call ${n.police}.` : `Call ${n.police} in an emergency. Go online once so I can save places near you.`;
  if (/police|number|emergency|call/.test(q)) return `Police: ${n.police}. Ambulance: ${n.ambulance}.`;
  return `I don't have that saved. Type a place or an address and I'll show the way there. In an emergency, call ${n.police}.`;
}

const chat = []; // [{you, text, place}]
let thinking = false, answerOpen = false;
// The card under the Ask bar: what she can ask, places that match, or the answer. Opening it closes Help and More.
function askedCard(kind) {
  const el = $("#asked");
  if (!el || nav) return null;
  if (kind !== "answer" && $("#drawer")?.dataset.kind) openCard(""); // an answer that arrives late never takes Help away
  el.dataset.kind = kind;
  return el;
}
function closeAsked() { const el = $("#asked"); if (el) { el.dataset.kind = ""; el.innerHTML = ""; } if (!thinking) answerOpen = false; }
// A tap on the map puts the suggestions away; an answer stays until she closes it.
function closeSuggestions() { if (["start", "suggest"].includes($("#asked")?.dataset.kind)) closeAsked(); }
function suggestCard(found) {
  if (!found.length) return startCard();
  const el = askedCard("suggest"); if (!el) return;
  el.innerHTML = `<div class="drawer">${found.map((x, i) => `<button class="sugg" data-s="${i}"><i class="pin"></i><span class="grow"><span class="label">${esc(x.name)}</span>${x.where ? `<span class="small">${esc(x.where)}</span>` : ""}</span><span class="small">${dist(x.meters)}</span></button>`).join("")}</div>`;
  el.querySelectorAll("[data-s]").forEach((b) => (b.onclick = () => { const x = found[+b.dataset.s]; $("#box").value = ""; $("#box").blur(); send(x.name, { name: x.name, at: x.at }); }));
}
// Before she types: the things people ask most, one tap each.
function startCard() {
  const el = thinking ? null : askedCard("start"); if (!el) return;
  el.innerHTML = `<div class="drawer"><div class="chips">${["Home", "Where can I get help?", "I think I'm being followed", "Which areas should I avoid?"].map((q) => `<button class="chip" data-q="${q}">${q}</button>`).join("")}</div></div>`;
  el.querySelectorAll("[data-q]").forEach((b) => (b.onclick = () => { $("#box").blur(); send(b.dataset.q); }));
}
// Her last question and Beacon's answer, in a card under the Ask bar on Home. Routes open the map by themselves.
function showAnswer() {
  const from = chat.map((l) => !!l.you).lastIndexOf(true), el = from < 0 ? null : askedCard("answer");
  if (!el) return;
  const lines = chat.slice(from + 1);
  answerOpen = true;
  el.innerHTML = `<div class="drawer answer"><div class="drawer-head"><p class="asked">${esc(chat[from].text)}</p><button class="drawer-x" id="closeanswer" aria-label="Close">${icon.close}</button></div>
    ${lines.map((l) => `<p class="said">${esc(l.text)}</p>${(l.sources || []).length ? `<details class="srcs"><summary>Sources</summary>${l.sources.map((x) => `<a target="_blank" rel="noopener" href="${esc(x.url)}">${esc(x.title)}</a>`).join("")}</details>` : ""}${l.go && lastGo ? `<button class="link left show" data-go="1">Show the route on the map</button>` : ""}${l.way ? `<button class="link left show" data-way="1">Show the way back on the map</button>` : ""}${l.look ? `<button class="link left show" data-look="${chat.indexOf(l)}">Show ${esc(l.look.name)} on the map</button>` : ""}${l.drive ? `<button class="link left show" data-drive="1">Show the drive to the hospital</button>${navigator.onLine && here.at ? `<a class="link left show" target="_blank" rel="noopener" href="${googleMapsLink([here.at.lat, here.at.lng], driveHere().at)}">Drive there in Google Maps</a>` : ""}` : ""}`).join("")}
    ${thinking && !lines.length ? '<p class="said" aria-live="polite"><span class="fam-dots" aria-hidden="true"><i></i><i></i><i></i></span></p>' : ""}</div>`;
  $("#closeanswer").onclick = closeAsked;
  el.querySelectorAll("[data-place]").forEach((b) => (b.onclick = () => home(b.dataset.place)));
  el.querySelectorAll("[data-drive]").forEach((b) => (b.onclick = () => { const d = driveHere(); if (!d) return; home(null, { route: { path: d.line, steps: [], metres: Math.round(d.km * 1000), minutes: d.minutes }, drive: d }); }));
  el.querySelectorAll("[data-look]").forEach((b) => (b.onclick = () => home(null, null, chat[+b.dataset.look].look)));
  el.querySelectorAll("[data-go]").forEach((b) => (b.onclick = () => home(null, lastGo)));
  el.querySelectorAll("[data-way]").forEach((b) => (b.onclick = () => home(null, here.at ? wayBack(herAt()) : null)));
}
const draw = () => showAnswer();
// known: a place she picked from the suggestions ({name, at}), so nothing has to be looked up again.
async function send(text, known = null) {
    text = text.trim();
    if (!text || thinking || nav) return;
    if (!$("#drawer")) backHome(); // asked from another screen: the answer shows on Home
    const pick = recommends(text) ? helpPlace() : null;
    chat.push({ you: true, text }); thinking = true; draw();
    const said = (reply, extra = {}) => { chat.push({ you: false, text: reply, ...extra }); thinking = false; draw(); };
    // "Home" / "way back": from the saved trip, with no network.
    const wantsHome = /^(go |take me |walk |walk me |way |way back )?home$/i.test(text.replace(/[?.!]+$/, ""));
    // "Home" with an exact address saved is the house on the bar; without one, the saved trip's way back.
    if (!known && wantsHome && exactStay(savedBooking())) { chat.pop(); thinking = false; answerOpen = false; closeAsked(); return goHome(); }
    if (!known && (wantsHome || /way back|back to (my |the )?(hotel|home|start)|get back/i.test(text)) && savedTrip()) {
      if (!here.at) return said("Turn on location so Beacon knows where you are.");
      const w = wayBack(herAt());
      if (w?.route) { chat.push({ you: false, text: wayText(w), way: true }); thinking = false; answerOpen = false; return home(null, w); }
      return said(wayText(w), { way: !!w?.partial });
    }
    if (!known && /going out tonight/i.test(text)) return said("Where are you going? Tell me the place, like \"I'm going to Bar Palladio, then back home\".");
    // "Tonight I'm going to X": save the streets, areas and both routes while online.
    // Help comes first: only clear plans ("tonight I'm going to X, then back") become a saved trip.
    const goingTo = !known && isPlanning(text) ? placeFromPlan(text) : null;
    if (goingTo) {
      if (!here.at) return said("Turn on location first, so Beacon can save the streets around you.");
      if (!navigator.onLine) return said("Beacon needs a connection once to save the way there and back. Ask again when you're online.");
      chat.push({ you: false, text: `Finding ${goingTo}…` }); draw();
      const step = (t) => { chat[chat.length - 1].text = t; draw(); };
      const place = await findPlace(goingTo, herAt(), city.name);
      if (!place) { chat.pop(); return said(`I couldn't find ${goingTo} on the map. Try its full name.`); }
      const trip = await planTrip({ from: herAt(), hotel: savedHotel(), place, city: city.name, countryCode: city.countryCode }, step);
      chat.pop();
      if (trip.error) return said(trip.error === "streets" ? "The map servers are busy. Try again in a minute; nothing was saved yet." : "I couldn't save a walking route for that trip. Try a place nearer by.");
      return said(`Saved for no signal: the way to ${place.name} and back. Back: ${dist(trip.back.metres)}, ${trip.back.minutes} min.${trip.back.dangerMetres ? ` It goes through an area to avoid for ${dist(trip.back.dangerMetres)}.` : ""}`, { way: true });
    }
    // An address or "directions to X", as in a maps app: the walking route from here, around the areas to avoid, on the map.
    // quiet: the text only might be a place (a bare name like "Navy Pier"); if it isn't one nearby, say nothing and go on.
    const goTo = async (...args) => {
      if (nav) return false; // never while she navigates: a new route would be a new late check
      finding = true; syncPlanning();
      try { return await findWay(...args); } finally { finding = false; syncPlanning(); }
    };
    const findWay = async (dest, quiet, known = null) => {
      const sayNo = (reply) => { if (!quiet) said(reply); return !quiet; };
      // Never from the last visit's spot: the route would start where she isn't.
      if (!here.at) return sayNo("Turn on location first, so Beacon knows where the route starts.");
      // A place whose spot is known needs no lookup, so the saved streets can lead there with no connection.
      if (!navigator.onLine && !known) return sayNo("Beacon can't look up new places without internet. Tap a place on the map, or Home.");
      if (!quiet) { chat.push({ you: false, text: `Finding ${dest}…` }); draw(); }
      const from = herAt();
      const place = known || (await findPlace(dest, from, city.name, true)) || (quiet ? null : await findPlace(dest, from, city.name));
      if (!quiet) chat.pop();
      if (!place) return sayNo(`I couldn't find "${dest}" on the map. Try the full address with the city.`);
      const far = meters({ lat: from[0], lng: from[1] }, { lat: place.at[0], lng: place.at[1] });
      if (far > MAX_WALK_M) return sayNo(tooFar(place.name, far));
      chat.push({ you: false, text: `Working out the way to ${place.name}, around the areas to avoid…` }); draw();
      const go = await routeTo({ from, place, city: city.name, countryCode: city.countryCode }).catch(() => ({ error: "streets" })); // never stuck on "thinking"
      chat.pop();
      if (go.error) { said(noWay(go.error, place.name)); return true; }
      lastGo = go;
      chat.push({ you: false, text: `To ${place.name}: ${wayText(go)}`, go: true }); thinking = false; answerOpen = false;
      showRoute(go); // straight to the map, as a maps app does
      return true;
    };
    if (known) return goTo(known.name, false, known);
    // "Home" with no saved trip: the address she gave Beacon, if she is near it.
    if (wantsHome) return said("Beacon doesn't know where home is yet. Add your address under More, then Home gives you the way.");
    const dest = destinationFrom(text);
    if (dest) return goTo(dest, false);
    // A few words that aren't a question about safety ("Navy Pier", "Art Institute"): try them as a place first.
    const bare = text.replace(/[?.!]+$/, "");
    const mightBePlace = bare.split(/\s+/).length <= 6 && !/\?$/.test(text) && !/\b(help|police|follow\w*|scared|danger\w*|unsafe|safe|hurt|hospital|doctor|sick|bleed|pharmac\w*|medicine|emergency|number|call|scam|legit|area|avoid|hotel|back|hi|hello|hey|thanks?|ok|yes|no)\b/i.test(text);
    if (mightBePlace && (await goTo(bare, true))) return;
    // "Show me the dangerous areas in Lisbon" (before booking a hotel there): look that city up and offer its map.
    const named = navigator.onLine ? cityAsked(text) : null, other = named && (await findCity(named));
    if (other && other.name.toLowerCase() !== (city.name || "").toLowerCase()) {
      chat.push({ you: false, text: `Looking up areas to avoid in ${other.name}. The first time for a city, this can take a minute…` }); draw();
      await researchAreas(other.name, other.country);
      chat.pop();
      const areas = lookAreas(other);
      return said(areas.length ? `${areas.length} ${areas.length === 1 ? "area" : "areas"} to avoid at night in ${other.name}, ${other.country}: ${areas.slice(0, 6).map((a) => a.name).join("; ")}${areas.length > 6 ? "; and more" : ""}. From travel advice and local reports; open the map to see where they are.`
        : `I found no areas to avoid named for ${other.name}, ${other.country} in travel advice or reports. That doesn't mean everywhere there is safe: ask your hotel which streets to skip at night.`, { look: other });
    }
    const earlier = chat.slice(-5, -1).map((l) => `${l.you ? "Traveler" : "Beacon"}: ${l.text}`).join("\n") || "(nothing yet)";
    // Online: Gemini with Google Search answers first (Beacon's server). No signal, or no answer: the hybrid model below.
    const web = await askOnline({ question: text, city: city.name, country: city.country, facts: facts(), earlier });
    if (web) return said(web.text, { sources: web.sources, place: pick?.name || null, drive: /hurt|hospital|doctor|bleed|sick|ambulance/i.test(text) && !!driveHere() });
    const ai = await askAi(`You are Beacon, a calm, practical companion for someone traveling${inCity()}.
${SCOPE}
For those subjects, give a real, useful answer.
- For anything near her (places to get help, phone numbers, distances, areas to avoid), use the FACTS below: copy names and numbers exactly and never invent one.
- When the FACTS don't cover one of those subjects, answer from what you know. Be specific and practical. If it may have changed, say "check locally".
- Only when she asks how to get to a place: tell her to type its name and Beacon shows the walking route around areas to avoid. Otherwise don't mention routes.
- Never refuse one of those subjects and never say you don't have something saved. Be short: the answer first, then what to do. At most 2 short sentences, 40 words in all. Plain words, no headings, no lists. Talk to her directly and never mention "the facts".${pick ? `\nRecommend ${pick.name} first.` : ""}
FACTS
${facts()}
EARLIER
${earlier}
QUESTION: ${text}`, { feature: "ask" });
    // Off-topic: the one fixed reply. But never a refusal to someone who may be in trouble: the plain rules answer.
    const off = isOffTopic(ai?.text);
    if (off && !isUrgent(text)) return said(OFF_TOPIC);
    const reply = off ? plainAnswer(text) : ai?.text ?? plainAnswer(text);
    // Nothing to say about it: before giving up, see if it is a place she wants to walk to.
    if (/don'?t have that saved/i.test(reply) && !mightBePlace && (await goTo(bare, true))) return;
    said(reply, { place: pick?.name || null, drive: /hurt|hospital|doctor|bleed|sick|ambulance/i.test(text) && !!driveHere() });
}

// ---------- SOS: a few words in, a clear message out, sent as a push alert ----------
function sos(note = "", draft = "") {
  const people = store.contacts;
  app.innerHTML = `<div class="screen focus">
    <button class="back-inline" id="back" aria-label="Back">${icon.back}</button>
    <h1>What's happening?</h1>
    <textarea class="field" id="note" placeholder="A few words are enough">${esc(note)}</textarea>
    <div class="chips">${["Being followed", "Feel unsafe", "Hurt", "Lost", "Robbed"].map((q) => `<button class="chip" data-pick="${q}">${q}</button>`).join("")}</div>
    <p class="error" id="error"></p>
    ${draft ? `<div class="card col msgcard"><div class="row-between"><div class="label">Message to ${esc(joinNames(people.map((c) => c.name)))}</div></div><textarea id="draft" aria-label="The message">${esc(draft)}</textarea></div>` : ""}
    <div class="grow"></div>
    ${draft ? `<button class="btn red" id="send">Send to ${esc(joinNames(people.map((c) => c.name)))}</button>` : `<button class="btn" id="write">Write the message</button>`}
    <a class="link center-self" href="tel:${police()}">Call ${police()} instead</a>
  </div>`;
  const noteBox = $("#note");
  $("#back").onclick = backHome;
  app.querySelectorAll("[data-pick]").forEach((b) => (b.onclick = () => { noteBox.value = noteBox.value.trim() ? `${noteBox.value.trim()}, ${b.dataset.pick.toLowerCase()}` : b.dataset.pick; }));
  if (!draft) {
    $("#write").onclick = async () => {
      const text = noteBox.value.trim();
      if (!text) return ($("#error").textContent = "Type or tap what's happening first.");
      $("#write").disabled = true; $("#write").textContent = "Writing…";
      const who = store.name || "Your contact";
      const map = here.at ? `\nWhere: https://maps.google.com/?q=${here.at.lat.toFixed(5)},${here.at.lng.toFixed(5)}` : "";
      const ai = await askAi(`Rewrite this emergency note into a clear SOS message for family. Max 50 words. Third person about ${who}${inCity()}.
Keep every fact; add none. End with: "Call ${who} now. If there is no answer, call ${police()}."
Note: "${text}"`, { feature: "sos" });
      sos(text, (ai?.text ?? `${who} needs help${inCity()}: ${text}. Call ${who} now. If there is no answer, call ${police()}.`) + map);
    };
  } else {
    // Sent by Beacon itself, as a push alert. With no internet it waits and goes when it can.
    $("#send").onclick = async () => {
      $("#send").disabled = true; $("#send").textContent = "Sending…";
      const text = $("#draft").value, message = text.replace(/\s*Where: https?:\/\/\S+/g, "").trim();
      const r = await sendAlert("sos", { message, lat: here.at?.lat, lng: here.at?.lng });
      sent(r);
    };
  }
}

// Hold for SOS: the alert goes by itself, with where she is, the moment the hold completes. No typing first:
// she can add what's happening afterwards (a second alert with her words).
async function sosNow() {
  const who = store.name || "Your contact";
  const message = `${who} needs help${inCity()}. Call ${who} now. If there is no answer, call ${police()}.`;
  app.innerHTML = `<div class="screen center focus" style="text-align:center"><h1>Sending your SOS…</h1><a class="btn red" href="tel:${police()}" style="display:grid;place-items:center;text-decoration:none">Call ${police()}</a></div>`;
  const r = await sendAlert("sos", { message, lat: here.at?.lat, lng: here.at?.lng });
  sent(r, true);
}

function sent({ status, count } = {}, addWords = false) {
  const place = helpPlace(), first = store.contacts[0], reached = status === "sent" && count > 0;
  app.innerHTML = `<div class="screen center focus" style="text-align:center">
    <h1>${reached ? `Your SOS reached ${count === 1 ? "1 person" : `${count} people`}` : status === "waiting" ? "Your SOS hasn't been sent yet" : "Your SOS didn't reach anyone"}</h1>
    <p class="small">${reached ? "Their phones showed your message and where you are." : status === "waiting" ? "It needs internet. Keep Beacon open: it sends by itself when you're back online. If you have phone signal, call now:" : "Your people may not have turned on Beacon alerts. Call now:"}</p>
    ${reached || !first ? "" : `<a class="btn" href="tel:${esc(first.phone)}" style="display:grid;place-items:center;text-decoration:none">Call ${esc(first.name)}</a>`}
    <a class="btn red" href="tel:${police()}" style="display:grid;place-items:center;text-decoration:none">Call ${police()}</a>
    ${addWords ? '<button class="btn quiet" id="words">Add what\'s happening</button>' : ""}
    ${place ? `<button class="outline" id="go" style="width:100%;text-align:left"><i class="dot big" style="background:${KIND_COLOR[place.kind]}"></i><div><div class="label">Walk to ${esc(place.name)}</div><p class="small">${dist(place.meters)}, open 24 hours</p></div></button>` : ""}
    <div class="grow"></div><button class="link" id="back">Back to the map</button></div>`;
  $("#go")?.addEventListener("click", () => home(place.name, homeArgs[1]));
  $("#words")?.addEventListener("click", () => sos());
  $("#back").onclick = backHome;
}

// Redraws the scan screen when the city or its saved scams change while it's open.
function refreshScan() { if (app.querySelector("h1")?.textContent === "Is this legit?" && app.querySelector("#photo")) openScan(); }

// ---------- Start ----------
if (new URLSearchParams(location.search).has("reset")) store.reset();
loadVectorMap(); // starts fetching the map library while the first screen shows
if ("serviceWorker" in navigator) {
  // A new version of Beacon takes over as soon as it has downloaded; reload once so she sees it on this open,
  // not the next one (a Home Screen app is rarely closed all the way).
  const had = !!navigator.serviceWorker.controller; let reloaded = false;
  navigator.serviceWorker.addEventListener("controllerchange", () => { if (had && !reloaded && !nav) { reloaded = true; location.reload(); } });
  navigator.serviceWorker.register("sw.js").then((r) => r.update()).catch(() => {});
}
// Chrome downloads its built-in model once, after the first tap on the page (Firebase AI Logic's
// initializeDeviceModel). A small line at the bottom shows the progress; nothing waits for it.
function showAiProgress(loaded) {
  let note = document.getElementById("ai-status");
  if (!note) { if (loaded >= 1) return; note = Object.assign(document.createElement("div"), { id: "ai-status" }); note.setAttribute("role", "status"); document.body.append(note); }
  note.textContent = loaded >= 1 ? "Ready to use offline" : `Getting ready to use offline · ${Math.round(loaded * 100)}%`;
  if (loaded >= 1) setTimeout(() => note.remove(), 2500);
}
document.addEventListener("click", () => warmUp(showAiProgress), { once: true });
const devAt = ["localhost", "127.0.0.1"].includes(location.hostname) && new URLSearchParams(location.search).get("at");
if (devAt) { const [lat, lng] = devAt.split(",").map(Number); here.at = { lat, lng }; here.accuracy = 10; here.fixAt = Infinity; recordTrail(here.at); arriveAt(here.at, refreshScan).then(keepZones); placesAround(here.at).then((p) => { here.places = p; redraw(); }); }
else if (store.setupDone) watchGps(); // new users are asked on the onboarding's location screen
research(refreshScan); // the city from your last visit, if there was one; a new position starts it again
// Until the phone says where you are, show places around the last saved spot (if any). Never a made-up city.
if (!here.places.length && saved()?.center) placesAround(saved().center).then((p) => { if (here.places.length) return; here.places = p; redraw(); });
// Answers "how is she?" while Beacon is open, once her people have their link.
const herCtx = () => ({ city: city.name, areas: areasNow(city.name), wayBack: (at) => wayBack(at) });
function answer() { if (store.trip) { startAnswering(herCtx); startSaving(herCtx); } }
answer();
const counts = () => {
  const near = where() ? here.places.filter((p) => meters(where(), p) < FAR) : here.places; // not the last city's
  const k = (kind) => near.filter((p) => p.kind === kind && (kind !== "pharmacy" || p.open24h)).length;
  const h = where() && nearest(here.places, where(), ["hospital"]);
  return { hospitals: k("hospital"), police: k("police"), pharmacies: k("pharmacy"), scams: scamsHere().length, researching: city.researching,
    areas: researchedAreas(city.name).length, areasResearching: areaState.researching,
    nearestHospital: h ? `${h.name}, ${dist(h.meters)}` : "", placesDone: !!near.length || (!!where() && !city.researching) };
};
const onPosition = async (pos) => {
  here.at = { lat: pos.coords.latitude, lng: pos.coords.longitude }; here.accuracy = pos.coords.accuracy ?? null; recordTrail(here.at);
  arriveAt(here.at, refreshScan); here.places = await placesAround(here.at); keepHospitalDrive();
};
if (store.setupDone && store.contacts.length) home();
else onboarding(app, { city: () => ({ name: city.name, country: city.country }), numbers, counts, near: where, onPosition, done: () => { store.setupDone = true; watchGps(); answer(); home(); } });
