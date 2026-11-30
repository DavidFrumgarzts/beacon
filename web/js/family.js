// The family view: what a trusted contact sees after opening the link in the SOS text.
// Top to bottom: who and since when, the map with the latest position and trail, how old that position
// is, "What's happening and what should I do?", the local emergency numbers as big call links, the
// message that was sent, and the list of what happened. It updates by itself.
// The wording uses the traveler's name and never "she" or "he": the page does not know which fits.
// `watch(onState)` supplies the data and returns { stop, replay? }: js/familydata.js for a real link,
// js/demo.js for /demo. This file only draws; it never talks to Firebase.
import { esc } from "./html.js";
import { createFamilyMap } from "./familymap.js";
import { summaryTemplate, writeSummary } from "./summary.js";
import { ageText, clockText, latestFix, timelineItems, trail, travelerName } from "./timeline.js";
import { askHow, askerName, lastAnswerAt, travelerNameOf, watchLatest } from "./familyask.js";
import { alertsState, turnOnAlerts } from "./familyalerts.js";
import { waitingText } from "./checkin.js";

// Plain words for every state that has nothing to show yet.
const NOTES = {
  loading: ["Opening the link…", ""],
  "bad-link": ["This link doesn't look right", "Copy the whole link from the message and try again. If you are worried, call the person who sent it."],
  waiting: ["Nothing from the phone yet", "The phone may not have an internet connection right now. This page fills in by itself as soon as it does. Until then, call the person who sent it, and use the location in the text message."],
  "no-incident": ["No SOS right now", "This link is working. If an SOS starts, it shows here by itself."],
  off: ["This link has been turned off", "The traveler stopped sharing with this link. If you are worried, call them."],
  offline: ["Can't reach Beacon right now", "Check this device's internet connection. The page keeps trying. The location in the last alert still works."],
};
// The round status mark at the top, like the "SOS sent" screen: red while the SOS is on, a green check once it is over.
const MARK = {
  live: '<svg class="check" viewBox="0 0 132 132" aria-hidden="true"><circle cx="66" cy="66" r="64" fill="none" stroke="#E5484D" stroke-opacity=".18" stroke-width="3"/><circle cx="66" cy="66" r="46" fill="#FDE4E4"/><circle cx="66" cy="66" r="20" fill="none" stroke="#E5484D" stroke-width="5"/><circle cx="66" cy="66" r="8" fill="#E5484D"/></svg>',
  ok: '<svg class="check" viewBox="0 0 132 132" aria-hidden="true"><circle cx="66" cy="66" r="64" fill="none" stroke="#22A06B" stroke-opacity=".18" stroke-width="3"/><circle cx="66" cy="66" r="46" fill="#E4F4EC"/><path d="M48 67l12 12 24-26" stroke="#22A06B" stroke-width="6" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>',
};
const PHONE = '<svg viewBox="0 0 24 24" fill="none" stroke="#E07A2B" stroke-width="2" stroke-linejoin="round"><path d="M5 4h4l2 5-2.5 1.5a11 11 0 005 5L15 13l5 2v4a2 2 0 01-2 2A16 16 0 013 6a2 2 0 012-2z"/></svg>';
const AI_GAP_MILLIS = 20_000; // the summary is rewritten on new events only, and never more often than this

export function familyScreen(app, watch, { demo = false, shareId = null } = {}) {
  // The two .fam-col boxes only matter on desktop (styles.css): the details | the map | numbers, message and
  // what happened. On a phone they add nothing (display: contents) and the order is the same single column.
  app.innerHTML = `<div class="screen fam">
    <div class="fam-col fam-a">
    <header class="fam-head"><span class="small"><img class="logo" src="/icons/mark.svg" alt="">Beacon${demo ? " demo" : ""}</span><div id="fam-title" class="fam-head"></div></header>
    ${demo ? '<div class="fam-demo"><div class="row-between"><span class="small" style="color:var(--ink)">A made-up incident in Lapa, Rio, replayed about 12 times faster. Nothing here is real.</span><button class="link small" id="fam-replay" style="flex:none">Play again</button></div><div class="bar"><i id="fam-bar"></i></div></div>' : ""}
    ${shareId ? `<div id="fam-hero" class="fam-hero"><div class="fam-art"><span class="fam-shape a"></span><span class="fam-shape b"></span><img class="l1" src="/live/img/intro/3-people-objects.webp" alt=""><img class="l2" src="/live/img/intro/3-people-people.webp" alt="Two people at home look at a phone together."></div>
      <h1 id="fam-how">How are they?</h1><p class="fam-pill" id="fam-pill" hidden><i></i>No SOS right now</p></div>` : ""}
    ${shareId ? '<div id="fam-ask" class="card col"></div><div id="fam-alerts" class="card col"></div>' : ""}
    <div id="fam-note" class="card col"></div>
    <div id="fam-summary" class="card col fam-ready" hidden></div>
    </div>
    <div class="card fam-where" id="fam-grid" hidden><div id="fam-map" class="fam-map" role="img" aria-label="Map of the latest position and the trail"></div><div id="fam-last"></div></div>
    <div class="fam-col fam-b fam-ready" hidden>
      <section id="fam-numbers" class="fam-section"></section>
      <div id="fam-message" class="card col"></div>
      <div id="fam-timeline" class="card col"></div>
    </div></div>`;
  const $ = (id) => app.querySelector(`#${id}`);
  let state = { status: "loading" }, map = null, mapAsked = false;
  let summary = { text: "", source: null }, summaryKey = "", aiTimer = null, lastAiAt = 0;

  function drawSummary() {
    $("fam-summary").innerHTML = `<h2>What's happening and what should I do?</h2><p class="fam-text">${esc(summary.text)}</p>
      <p class="small" style="padding-top:4px;border-top:1px solid var(--line)">Beacon only knows what the phone reported. It cannot tell what is really happening.</p>`;
  }
  // The fixed wording shows at once. AI may replace it, on new events only (never on a timer).
  function refreshSummary() {
    const key = `${state.incident.id}|${state.incident.phase}|${state.updates.length}`;
    if (key === summaryKey) return;
    summaryKey = key;
    summary = { text: summaryTemplate(state.incident, state.updates), source: null };
    drawSummary();
    const { incident, updates } = state;
    clearTimeout(aiTimer);
    aiTimer = setTimeout(async () => {
      lastAiAt = Date.now();
      const written = await writeSummary(incident, updates);
      if (summaryKey === key && written.source && $("fam-summary")) { summary = written; drawSummary(); }
    }, Math.max(0, AI_GAP_MILLIS - (Date.now() - lastAiAt)));
  }

  function drawLast() {
    const fix = latestFix(state.updates), now = Date.now();
    $("fam-last").innerHTML = fix
      ? `<div class="tile"><i></i></div><div style="flex:1;min-width:0"><div class="label">Last seen ${esc(ageText(fix.atMillis, now))}</div>
         <p class="small">${esc(clockText(fix.atMillis))} your time${fix.accuracyMeters >= 1 ? ` · within about ${Math.round(fix.accuracyMeters)} m` : ""}${fix.batteryPercent != null ? ` · phone battery ${Math.round(fix.batteryPercent)}%` : ""}</p>
         <a class="link small" target="_blank" rel="noopener" href="https://maps.google.com/?q=${fix.lat.toFixed(5)},${fix.lng.toFixed(5)}">Open this spot in Google Maps</a></div>`
      : `<div class="tile" style="background:var(--line)"><i style="background:var(--muted)"></i></div><div><div class="label">No location yet</div><p class="small">The phone has not reported a GPS position.</p></div>`;
  }

  // Where the traveler is: during an SOS the incident's trail; otherwise the latest update her phone saved
  // (her last hour, locked with the key in the link). The map follows by itself as new updates arrive.
  const livePoints = () => (latest.status === "saved" ? [...(latest.trail || []).map((p) => [p[1], p[0]]), ...(latest.at ? [[latest.at.lng, latest.at.lat]] : [])] : []);
  function drawWhere() {
    const ready = state.status === "ready", points = ready ? trail(state.updates ?? []) : livePoints();
    const was = $("fam-grid").hidden;
    $("fam-grid").hidden = !(ready || points.length);
    if ($("fam-grid").hidden) return;
    if (!ready) {
      const t = latest.at?.t || latest.savedAt, at = latest.at;
      $("fam-last").innerHTML = `<div class="tile"><i></i></div><div style="flex:1;min-width:0"><div class="label">Last seen ${esc(ageText(t, Date.now()))}</div>
        <p class="small">${esc(clockText(t))} your time</p>
        ${at ? `<a class="link small" target="_blank" rel="noopener" href="https://maps.google.com/?q=${at.lat},${at.lng}">Open this spot in Google Maps</a>` : ""}</div>`;
    }
    if (!mapAsked) {
      mapAsked = true;
      createFamilyMap($("fam-map")).then((made) => {
        map = made;
        if (map) map.show(state.status === "ready" ? trail(state.updates ?? []) : livePoints());
        else $("fam-map").innerHTML = '<p class="small fam-nomap">The map could not load. Use "Open this spot in Google Maps" below.</p>';
      });
    }
    if (was) map?.resize();
    map?.show(points);
  }

  function draw() {
    const ready = state.status === "ready";
    app.querySelectorAll(".fam-ready").forEach((el) => (el.hidden = !ready)); $("fam-note").hidden = ready;
    app.querySelector(".fam").classList.toggle("fam-live", ready);
    if (demo && state.progress != null) $("fam-bar").style.width = `${Math.round(state.progress * 100)}%`;
    if (!ready) {
      const [title, detail] = demo && state.status === "no-incident" ? ["Waiting for the first alert…", "The replay is starting."] : NOTES[state.status] ?? NOTES.offline;
      $("fam-title").innerHTML = ""; summaryKey = "";
      $("fam-note").innerHTML = `<h2>${esc(title)}</h2>${detail ? `<p class="small">${esc(detail)}</p>` : ""}`;
      // With the picture on top, "no SOS" is a small green line under the headline, not a card.
      const quiet = !!$("fam-hero") && state.status === "no-incident";
      if ($("fam-hero")) { $("fam-hero").hidden = false; $("fam-pill").hidden = !quiet; }
      if (quiet) $("fam-note").hidden = true;
      drawWhere();
      return;
    }
    if ($("fam-hero")) $("fam-hero").hidden = true;
    const { incident, updates } = state, name = travelerName(incident), e = incident.emergency || {}, ended = incident.phase === "Resolved";
    $("fam-title").innerHTML = `${MARK[ended ? "ok" : "live"]}<h1>${esc(name)}'s SOS <span class="state ${ended ? "ok" : "live"}">${ended ? "Ended" : "Active"}</span></h1>
      <p class="small">${esc(incident.city)}, ${esc(incident.country)} · started ${esc(clockText(incident.startedAtMillis))} your time${state.fromCache ? " · showing what this device saved; it is offline" : ""}</p>`;
    drawLast(); refreshSummary();
    const dial = (number) => `tel:${esc(number.replace(/[^\d+]/g, ""))}`;
    const tel = (label, number) => (number ? `<a class="tel outline" href="${dial(number)}"><div class="tile">${PHONE}</div><div style="min-width:0"><div class="label">${esc(label)}</div><p class="small">${esc(number)}</p></div></a>` : "");
    $("fam-numbers").innerHTML = `<h2>Emergency numbers in ${esc(incident.city)}</h2>
      ${e.police ? `<a class="tel btn red" href="${dial(e.police)}">Call police ${esc(e.police)}</a>` : ""}${tel("Ambulance", e.ambulance)}${tel(e.embassyName, e.embassyPhone)}
      <p class="small" style="padding:0 4px">Short local numbers usually only work from inside ${esc(incident.country)}. From another country, call the embassy line and give them the location above.</p>`;
    $("fam-message").hidden = !incident.message;
    $("fam-message").innerHTML = `<h2>The message that was sent</h2><p class="fam-text">${esc(incident.message)}</p>`;
    $("fam-timeline").innerHTML = `<h2>What happened</h2><ol class="fam-list">${timelineItems(incident, updates).map((item) =>
      `<li class="k-${item.kind}"><div><time>${esc(clockText(item.atMillis))}</time><div class="label">${esc(item.title)}</div>${item.detail ? `<p class="small">${esc(item.detail)}</p>` : ""}</div></li>`).join("")}</ol>`;
    drawWhere();
  }

  // "Ask how {name} is": her phone answers by itself; the answer is locked for this browser only.
  let who = "", ask = { status: "idle" }, stopAsk = () => {};
  function drawAsk() {
    if (!$("fam-ask")) return;
    const typed = $("fam-me")?.value; // kept when the card redraws while they type
    const asked = ask.status !== "idle";
    const them = who || "them";
    const how = who ? `How is ${esc(who)}?` : "How are they?";
    if ($("fam-how")) $("fam-how").innerHTML = how;
    $("fam-ask").innerHTML = `${state.status === "ready" ? `<h2>${how}</h2>` : ""}${latestHtml()}
      ${ask.status === "answered" ? `<p class="fam-text">${esc(ask.text)}</p><p class="small">Answered ${esc(clockText(ask.answeredAt))} your time by ${who ? `${esc(who)}'s` : "their"} phone${ask.at ? ` · <a class="link" target="_blank" rel="noopener" href="https://maps.google.com/?q=${ask.at.lat.toFixed(5)},${ask.at.lng.toFixed(5)}">Open in Google Maps</a>` : ""}</p>` : ""}
      ${ask.status === "waiting" || ask.status === "sending" ? `<p class="small fam-wait" aria-live="polite"><span class="fam-dots" aria-hidden="true"><i></i><i></i><i></i></span>${esc(waitingText(who || "their", lastAnswerAt()).replace("their's", "their"))}</p>` : ""}
      ${ask.status === "failed" ? '<p class="small">Couldn\'t send the question. Check this device\'s connection and try again.</p>' : ""}
      ${!asked || ask.status === "answered" || ask.status === "failed" ? `<input class="field" id="fam-me" placeholder="Your name, so ${esc(them)} can see who asked" value="${esc(typed ?? askerName())}">
        <button class="btn" id="fam-asknow">${who ? `Ask how ${esc(who)} is` : "Ask how they are"}</button>
        <p class="small">Only you can read the answer.</p>` : ""}`;
    $("fam-asknow")?.addEventListener("click", async () => {
      const me = $("fam-me").value.trim() || "Someone";
      stopAsk(); ask = { status: "sending" }; drawAsk();
      stopAsk = await askHow(shareId, me, (next) => { ask = next; drawAsk(); });
    });
  }
  // Her latest saved update (locked with the key in this link; js/familyask.js). Shown above "Ask".
  let latest = { status: "loading" };
  function latestHtml() {
    const them = who || "they", Them = who || "They";
    if (latest.status === "saved") {
      const t = latest.at?.t || latest.savedAt;
      return `<p class="fam-text">${esc(latest.text)}</p><p class="small">Saved by ${esc(who ? `${who}'s` : "their")} phone at ${esc(clockText(t))} your time</p>`;
    }
    if (latest.status === "no-key" || latest.status === "bad-key") return `<p class="small">To see ${esc(who ? `${who}'s` : "their")} saved updates here, ask ${esc(them === "they" ? "them" : them)} to send you the link again from Beacon.</p>`;
    if (latest.status === "none") return `<p class="small">${esc(Them)} ${who ? "hasn't" : "haven't"} saved an update yet. It shows here once Beacon is open on ${esc(who ? `${who}'s` : "their")} phone.</p>`;
    return "";
  }

  // "Get alerts on this phone": a notification by itself when something is off. No app to install.
  let alerts = shareId ? alertsState(shareId) : "unsupported";
  function drawAlerts() {
    if (!$("fam-alerts")) return;
    const her = who || "they", Her = who || "They";
    const body = {
      on: `<p class="small">Alerts are on. This phone tells you by itself if ${esc(her)} sends an SOS, walks into a red area, stays in one place for 5 minutes, or doesn't finish a walk in time. It needs that phone to be online with Beacon running.</p>`,
      off: `<p class="small">Get a notification by itself if ${esc(her)} sends an SOS, walks into a red area, stays in one place for 5 minutes, or doesn't finish a walk in time. It needs that phone to be online with Beacon running.</p><button class="btn" id="fam-alerton">Get alerts on this phone</button>`,
      failed: `<p class="small">Couldn't turn alerts on. Check this phone's connection and try again.</p><button class="btn" id="fam-alerton">Try again</button>`,
      blocked: '<p class="small">Notifications are blocked for this page. Turn them on in this browser\'s settings for this site, then reload.</p>',
      "home-screen": `<p class="small">On iPhone, alerts need this page on your Home Screen: tap the Share button <span aria-hidden="true">⬆︎</span>, then <b>Add to Home Screen</b>. Open Beacon from there and tap "Get alerts".</p>`,
      unsupported: '<p class="small">This browser can\'t show alerts. Try Chrome or Safari on your phone.</p>',
    }[alerts];
    $("fam-alerts").innerHTML = `<h2>Alerts</h2>${body}`;
    $("fam-alerton")?.addEventListener("click", async () => {
      $("fam-alerton").disabled = true; $("fam-alerton").textContent = "Turning on…";
      alerts = await turnOnAlerts(shareId); drawAlerts();
    });
  }

  if (shareId) {
    travelerNameOf(shareId).then((n) => { if (n) { who = n; drawAsk(); drawAlerts(); } });
    watchLatest(shareId, (next) => { latest = next; drawAsk(); if (state.status !== "ready") drawWhere(); });
    drawAlerts();
    setInterval(() => { if (ask.status === "waiting" || latest.status === "saved") drawAsk(); }, 60_000); // "checking every minute", and the update's age
    drawAsk();
  }

  const source = watch((next) => { state = next; if ($("fam-grid")) draw(); });
  const clock = setInterval(() => { if (!$("fam-grid")) { clearInterval(clock); source.stop?.(); } else if (state.status === "ready") drawLast(); else drawWhere(); }, 15_000);
  if (demo) $("fam-replay").onclick = () => { summaryKey = ""; source.replay?.(); };
  draw();
}
