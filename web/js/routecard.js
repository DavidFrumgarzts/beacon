// What the short route card says, and what stays on screen while she walks: the warnings. Pure logic.
// Nothing here says a route is safe: it only says what is known to be on it.
import { crosses, inZone, zoneLine } from "./unsafe.js";

const dist = (m) => (m < 1000 ? `${Math.round(m)} m` : `${(m / 1000).toFixed(1)} km`);
export const DANGER_ADVICE = "Stay on the main road and keep your phone ready."; // when there is no way around it
export const insideText = (name) => `${name} itself is inside an area to avoid.`;

// The streets plus both real ends: the last steps to the door can be in a red area even when the streets aren't.
export const withEnds = (from, path, to) => [from, ...path, to];

// "1.2 km · 15 min"
export const routeSummary = (r) => `${dist(r.metres)} · ${Math.max(1, r.minutes)} min`;

// Where a walk ends: its place, or the end of its line. null for a drive or no route.
export const endOf = (way) => (way?.drive || !way?.route?.path?.length ? null : way.to?.at || way.route.path[way.route.path.length - 1]);

// way: {route: {path, dangerMetres?}, to?: {name, at}} with path running from end to end. name: what to call its end
// when there is no `to` (a saved way back). areas: every area to avoid of
// the night. police: red zones from police data. Worked out again each time, so new areas count at once.
// -> one short line each (the iPhone app's words). The card and the walking map both show all of them, always.
export function routeWarnings(way, areas = [], police = [], name = "The end of this route") {
  const r = way?.route, out = [];
  if (!r?.path?.length) return out;
  const end = endOf(way);
  if (r.dangerMetres) out.push(`No way around it: ${dist(r.dangerMetres)} through an area to avoid.`);
  else if (areas.some((a) => crosses(r.path, a))) out.push("This route goes through an area to avoid."); // new since the route was made, or only at its ends
  if ([...areas, ...police].some((z) => inZone(end, z))) out.push(insideText(way.to?.name || name));
  const passes = zoneLine(r, null, police);
  if (passes) out.push(passes);
  return out;
}
