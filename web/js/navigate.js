// The walking map ("Navigate"): how far is left, whether she is on the blue line, and where the map looks. The same
// rules and words as the iPhone app (WalkGuide.swift). Only distances are said, never turns. Pure logic, and nothing
// here can change the route. Points are [lat, lng].
import { meters } from "./walkroute.js";
import { inZone, ringsOf } from "./unsafe.js";

export const OFF_M = 50, ARRIVED_M = 60, OLD_MS = 60000, EXTRA_MIN = 20;
const dist = (m) => (m < 1000 ? `${m} m` : `${(m / 1000).toFixed(1)} km`);

// Where she is along the line: {left, off, ahead} = metres still to walk, metres from her to the line, and which way
// the line goes from there (degrees from north, null at its end). Measured to the line itself, not its corners. Where
// the line passes the same spot twice, the first time counts, so what is left is never too little.
export function spotOn(path, at) {
  if (!path?.length) return null;
  const ky = 111195, kx = ky * Math.cos((at[0] * Math.PI) / 180); // flat metres around her (she is 0, 0)
  const pts = path.map((p) => [(p[1] - at[1]) * kx, (p[0] - at[0]) * ky]);
  if (pts.length < 2) return { left: 0, off: Math.hypot(...pts[0]), ahead: null };
  let total = 0;
  const hits = [];
  for (let i = 1; i < pts.length; i++) {
    const [ax, ay] = pts[i - 1], dx = pts[i][0] - ax, dy = pts[i][1] - ay, length = Math.hypot(dx, dy);
    const t = length ? Math.min(1, Math.max(0, -(ax * dx + ay * dy) / (length * length))) : 0;
    hits.push({ off: Math.hypot(ax + t * dx, ay + t * dy), done: total + t * length });
    total += length;
  }
  const near = Math.min(...hits.map((h) => h.off)) + 15; // GPS can't tell lines this close apart
  let hit = null;
  for (const h of hits) { if (h.off > near) { if (hit) break; continue; } if (!hit || h.off < hit.off) hit = h; }
  const now = pointAlong(pts, hit.done), next = pointAlong(pts, hit.done + 30), dx = next[0] - now[0], dy = next[1] - now[1];
  return { left: total - hit.done, off: hit.off, ahead: Math.hypot(dx, dy) < 5 ? null : ((Math.atan2(dx, dy) * 180) / Math.PI + 360) % 360 };
}
function pointAlong(pts, metres) {
  let rest = metres;
  for (let i = 1; i < pts.length; i++) {
    const [ax, ay] = pts[i - 1], [bx, by] = pts[i], length = Math.hypot(bx - ax, by - ay);
    if (length > 0 && rest <= length) return [ax + ((bx - ax) * rest) / length, ay + ((by - ay) * rest) / length];
    rest -= length;
  }
  return pts[pts.length - 1];
}

// Metres from her to an area's edge, 0 inside it. To the edge itself: a long side can be much nearer than its corners.
export const metresToEdge = (at, zone) => (inZone(at, zone) ? 0 : Math.min(...ringsOf(zone).map((ring) => spotOn([...ring, ring[0]], at).off)));

// A reading: {at, accuracy (metres or null), time}. Within 60 m, and only from a good reading taken since she pressed Navigate.
export const hasArrived = (fix, to, since) => !!fix && fix.time >= since && fix.accuracy != null && fix.accuracy <= ARRIVED_M && meters(fix.at, to) < ARRIVED_M;

// What the screen says: {message} or {left, minutes}. Says how far is left, or that she left the line, only from a
// good, new reading. Off the line it never says "go back": the straight way back could cross an area to avoid.
export function navStatus({ fix, path, now, denied = false, arrived = false }) {
  if (arrived) return { message: "You've arrived." };
  if (denied) return { message: "Location is off. Turn it on in Settings." };
  if (!fix) return { message: "Finding where you are…" };
  if (now - fix.time > OLD_MS) return { message: "GPS lost. The map may be behind." };
  const spot = fix.accuracy != null && fix.accuracy <= ARRIVED_M ? spotOn(path, fix.at) : null;
  if (!spot) return { message: "Finding where you are…" };
  if (spot.off > Math.max(OFF_M, 2 * fix.accuracy)) return { message: "You're off the blue line." };
  const metres = Math.max(10, Math.round(spot.left / 10) * 10);
  return { left: dist(metres), minutes: `${Math.max(1, Math.round(metres / 80))} min` };
}

// How long the screen stays on: until she arrives, or 20 minutes past the planned time, so a walk she forgot to end
// can't empty the battery.
export const screenOnFor = ({ arrived, startedAt, minutes }, now) => (arrived ? 0 : Math.max(0, startedAt + (minutes + EXTRA_MIN) * 60000 - now));

// Which way the map turns, and how far out it looks (zoom levels, 0 = close). With no compass: the way the line goes.
// Away from the line it looks from higher up, so the line stays in view. northUp: less motion, the map never turns.
export function navShot(path, at, facing, northUp = false) {
  const spot = spotOn(path, at), off = spot?.off ?? 0;
  return { bearing: northUp ? 0 : facing ?? (off <= OFF_M ? spot?.ahead : null) ?? null, out: off <= OFF_M ? 0 : Math.min(3.5, Math.max(0, Math.log2((off * 9) / 450))) };
}
