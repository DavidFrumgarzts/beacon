// When Beacon alerts her trusted people by itself (no tap), the same rules as the iPhone app: every red area she walks
// into (any source, any hour), every stop of 5 minutes away from where she's staying, and every walk not finished in
// time. Pure logic; live/js/notify.js sends. A web page can only do this while it's open.
import { meters } from "./walkroute.js";
import { inZone } from "./unsafe.js";

const MIN = 60000;
// Red zones from police data often overlap: they count as one area.
export const POLICE_NAME = "an area with many crime reports";
const police = (a) => a.origin === "Police data";
const key = (a) => (police(a) ? POLICE_NAME : a.id || a.name);

// Which areas to alert about now: walked into since the last position. Going out and in again within 5 minutes (GPS
// wobbles at an edge) is the same visit. lastAlerted: {key: time}, updated in place. -> {inside: Set, alert: [name]}
export function dangerAlerts(at, areas, wasInside, lastAlerted, now) {
  const inside = areas.filter((a) => inZone(at, a)), alert = [];
  for (const a of inside) {
    const k = key(a);
    if (wasInside.has(k) || now - (lastAlerted[k] ?? -Infinity) < 5 * MIN) continue;
    lastAlerted[k] = now;
    alert.push(police(a) ? POLICE_NAME : a.name);
  }
  return { inside: new Set(inside.map(key)), alert };
}

// Minutes she has stayed within radiusM of her last saved position. 0 when that position is older than 4 minutes
// (the GPS stopped). A gap of 5 minutes with no position ends the count: she may have left and come back.
export function stoppedMinutes(trail, now, radiusM = 40) {
  const last = trail[trail.length - 1];
  if (!last || now - last.t > 4 * MIN) return 0;
  let since = last.t;
  for (let i = trail.length - 2; i >= 0; i--) {
    if (meters([trail[i].lat, trail[i].lng], [last.lat, last.lng]) > radiusM || since - trail[i].t > 5 * MIN) break;
    since = trail[i].t;
  }
  return Math.floor((now - since) / MIN);
}

// Once per stop, anywhere but within 100 m of where she's staying (home: [lat,lng] or null).
export const shouldAlertStill = ({ at, home = null, minutes, alertedThisStop = false }) =>
  !alertedThisStop && minutes >= 5 && !(home && meters(at, home) <= 100);

// The walk on the map. Its time starts when it's shown, but only counts once she has walked 50 m: looking at a route
// alerts nobody. Arriving (within 100 m) or closing the route ends it.
export const watchRoute = ({ name, to, minutes, from = null, now }) => ({ name, to, minutes, from, startedAt: now, walking: false, done: false });
// Updates the route in place. True once: planned time plus 5 minutes has passed and she hasn't arrived.
// accuracy: the reading's, in metres. A rough one (over 100 m) can't say she has arrived, or it would stop a late alert.
export function routeIsLate(route, at, now, accuracy = null) {
  if (!route || route.done) return false;
  if (at) {
    route.from ??= at;
    if (meters(at, route.from) >= 50) route.walking = true;
    if (meters(at, route.to) < 100 && (accuracy ?? 0) <= 100) { route.done = true; return false; }
  }
  if (!route.walking || now < route.startedAt + (route.minutes + 5) * MIN) return false;
  return (route.done = true);
}
