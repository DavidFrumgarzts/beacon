// Alerts her trusted people by itself (no tap): SOS, walked into an area marked dangerous, stopped on the way
// back. Sent as free push notifications by the alertFamily function (backend/functions/index.js) to the people who
// opened her check-in link and turned on "Get alerts on this phone".
// With no signal the alert waits on this phone and goes as soon as there's a connection (checked every
// minute and when the phone comes back online). She sees every alert that went out.
import { firebase, signedIn, SDK } from "../../js/firebase.js";
import { store } from "../../js/store.js";
import { paused } from "./answering.js";
import { AUTOMATIC, drain, countFor } from "../../js/alertqueue.js";

const QUEUE = "beacon.alertQueue", LOG = "beacon.alertLog";
const read = (k) => { try { return JSON.parse(localStorage.getItem(k)) || []; } catch { return []; } };
const write = (k, v) => { try { localStorage.setItem(k, JSON.stringify(v)); } catch { /* full */ } };
export const alertsSent = () => read(LOG);
export const alertsWaiting = () => read(QUEUE).length;
// The first alert still waiting for internet, in words, or null.
export const alertWaiting = () => { const item = read(QUEUE)[0]; return item ? WHAT[item.kind] : null; };
const WHAT = { sos: "SOS", danger: "Walked into an area marked dangerous", still: "Hasn't moved for 5 minutes", late: "Didn't finish the route in time", ok: "I'm OK", ended: "SOS is over" };
// Phone-frame demo (web/phone/, ?frame=phone): nothing is sent; the demo page shows what would have gone.
const TEST_MODE = new URLSearchParams(location.search).get("frame") === "phone";

let call = null;
async function callable() {
  if (call) return call;
  const fb = await firebase();
  if (!fb || !(await signedIn())) return null;
  const { getFunctions, httpsCallable } = await import(`${SDK}/firebase-functions.js`);
  return (call = httpsCallable(getFunctions(fb.app, "us-central1"), "alertFamily", { timeout: 20000 }));
}

// Sends what's waiting. Alerts that can't go yet stay queued. Two senders that never wait for each other: what she sent
// herself, and the automatic alerts. An automatic one stuck on a weak signal can't hold back an SOS.
const flushing = {};
export function flush() {
  flushOf("auto");
  return flushOf("hers");
}
const laneOf = (kind) => (AUTOMATIC.includes(kind) ? "auto" : "hers");
function flushOf(lane) {
  const waiting = () => read(QUEUE).filter((q) => laneOf(q.kind) === lane);
  flushing[lane] ??= (async () => {
    try {
      await null; // always async: cleared before it is set, it would stay set, and nothing would be sent again
      if (!navigator.onLine) return;
      if (TEST_MODE) {
        for (const item of waiting()) {
          if (parent !== window) parent.postMessage({ beaconPhone: true, kind: "alert", what: WHAT[item.kind], names: store.contacts.map((c) => c.name), fields: item.data }, location.origin);
          log(item, "test mode: not sent");
        }
        return write(QUEUE, read(QUEUE).filter((q) => laneOf(q.kind) !== lane));
      }
      const send = await callable();
      if (!send) return;
      await drain(waiting, async (item) => {
        let gone = false;
        // Her trip isn't on the server yet (the SOS is still being saved): the server would refuse it for good. Next time.
        if (item.tripId === store.trip?.tripId && store.trip.created === false && Date.now() - item.at <= 24 * 3600000) return;
        if (Date.now() - item.at > 24 * 3600000) { log(item, "not sent: no connection for a day"); gone = true; }
        else {
          try { const r = await send({ kind: item.kind, tripId: item.tripId, ...item.data }); gone = true; log(item, r.data.sent ? `sent to ${r.data.sent}` : "nobody has alerts on yet", r.data.sent); }
          catch (e) {
            const code = String(e?.code || "");
            // Refused for good (bad request, not her trip, daily cap): drop it and say so. Anything else: later.
            if (/invalid-argument|resource-exhausted|permission-denied/.test(code)) { gone = true; log(item, code.includes("resource") ? "not sent: too many alerts today" : "not sent"); }
          }
        }
        if (gone) write(QUEUE, read(QUEUE).filter((q) => q.id !== item.id));
      });
    } finally { flushing[lane] = null; }
  })();
  return flushing[lane];
}
function log(item, status, count = 0) {
  write(LOG, [{ id: item.id, what: WHAT[item.kind], at: item.at, status, count, sentAt: Date.now() }, ...alertsSent()].slice(0, 30));
}

// kind: "sos" | "danger" | "still" | "late" | "ok" | "ended"; data: fields for backend/functions/texts.js. Danger, stopped and
// late respect "Pause". "I'm OK" never waits: arriving hours late, it would say she is fine when she may not be.
// Returns {status: "sent" | "waiting" (no connection yet) | "offline" ("I'm OK" only: not sent) | "nobody" (no link sent yet), count}.
export async function sendAlert(kind, data = {}) {
  const trip = store.trip;
  if (!trip?.tripId || !store.contacts.length) return { status: "nobody", count: 0 };
  if (AUTOMATIC.includes(kind) && paused()) return { status: "nobody", count: 0 };
  const item = { id: crypto.randomUUID(), kind, at: Date.now(), tripId: trip.tripId, data: { ...data, name: store.name || "" } };
  write(QUEUE, [...read(QUEUE), item]);
  await flushOf(laneOf(kind));
  if (read(QUEUE).some((q) => q.id === item.id)) {
    if (kind !== "ok") return { status: "waiting", count: 0 };
    write(QUEUE, read(QUEUE).filter((q) => q.id !== item.id));
    return { status: "offline", count: 0 };
  }
  return { status: "sent", count: countFor(alertsSent(), item.id) };
}

setInterval(() => { if (read(QUEUE).length) flush(); }, 60000);
addEventListener("online", () => flush());
if (read(QUEUE).length) flush();
