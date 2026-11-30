// Streets saved on this device while online, so Beacon's own router works with no connection: which places need
// saving, which saved areas a walk can use, and the walk itself. The same rules as the iPhone app (SavedStreets.swift).
// Pure logic; live/js/streetstore.js keeps them. Street data © OpenStreetMap contributors (ODbL).
// Points are [lat, lng]; an area is {id, box: [south, west, north, east], savedAt}.
import { buildGraph, meters, onMainStreets, route } from "./walkroute.js";
import { boxFor } from "./trip.js";

export const RADII = [2000, 1000]; // a big, dense city can be too much for the map servers: then the smaller one
export const FRESH_MS = 30 * 86400000, KEEP_AREAS = 6, RETRY_MS = 180000;
const SPARE_M = 500; // saved again before she walks out of it
const MAX_SNAP_M = 250; // farther than this from the connected streets, a route would start or end somewhere else

export const boxAround = (p, radius) => boxFor(p, p, radius);

// Is the point in the box, at least `spare` metres from its edges?
export function covers(box, p, spare = 0) {
  if (box?.length !== 4) return false;
  const dLat = spare / 111320, dLng = spare / (111320 * Math.max(0.01, Math.cos((p[0] * Math.PI) / 180)));
  return p[0] >= box[0] + dLat && p[0] <= box[2] - dLat && p[1] >= box[1] + dLng && p[1] <= box[3] - dLng;
}

// The first of these places (where she is, where she's staying) with no fresh streets around it, or null.
export const needed = (places, areas, now) => places.find((p) => !areas.some((a) => now - a.savedAt < FRESH_MS && covers(a.box, p, SPARE_M))) || null;

// The saved areas for a walk, or null when one of its ends isn't saved. Old streets are better than none.
export function areasFor(a, b, all) {
  if (!all.some((x) => covers(x.box, a)) || !all.some((x) => covers(x.box, b))) return null;
  const [s, w, n, e] = [Math.min(a[0], b[0]), Math.min(a[1], b[1]), Math.max(a[0], b[0]), Math.max(a[1], b[1])];
  return all.filter(({ box }) => box[0] <= n && box[2] >= s && box[1] <= e && box[3] >= w);
}

// The list after saving `fresh`, and the ids to delete: an area around the same middle that is no bigger, then past
// KEEP_AREAS the oldest, but never the ones around `keep`.
export function afterSaving(old, fresh, keep) {
  const same = ({ box }) => Math.abs(box[0] + box[2] - fresh.box[0] - fresh.box[2]) < 0.001 && Math.abs(box[1] + box[3] - fresh.box[1] - fresh.box[3]) < 0.001
    && box[2] - box[0] <= fresh.box[2] - fresh.box[0] + 0.0001;
  const all = [...old.filter((a) => !same(a)), fresh];
  const spare = all.filter((a) => !keep.some((p) => covers(a.box, p))).sort((a, b) => a.savedAt - b.savedAt);
  const drop = new Set(spare.slice(0, Math.max(0, all.length - KEEP_AREAS)));
  const kept = all.filter((a) => !drop.has(a));
  return { kept, remove: old.filter((a) => !kept.includes(a)).map((a) => a.id) };
}

// Only what the router reads, about half the size.
const TAGS = ["highway", "name", "ref", "lit", "service", "tunnel", "foot", "access", "leisure", "landuse"];
export const slim = (ways) => ways.filter((w) => w.geometry?.length >= 2).map((w) => ({
  tags: Object.fromEntries(TAGS.filter((k) => w.tags?.[k] != null).map((k) => [k, w.tags[k]])),
  geometry: w.geometry.filter(Boolean).map(({ lat, lon }) => ({ lat, lon })),
}));

// The ways with a point in the box: a short walk doesn't need the whole area's streets (building them all is slow).
export const near = (ways, box) => ways.filter((w) => w.geometry.some((p) => covers(box, [p.lat, p.lon])));

// The walk around `avoid` on these streets: {safe, fastest}, or null when they don't connect the two places. Never a
// guess: if an end is far from the connected streets (two saved areas with a gap between them), there is no route.
export function walkOn(ways, a, b, avoid) {
  const g = buildGraph(near(ways, boxFor(a, b)), avoid), snap = onMainStreets(g), from = snap(a), to = snap(b);
  if (!from || !to || meters(a, from) > MAX_SNAP_M || meters(b, to) > MAX_SNAP_M) return null;
  const safe = route(g, from, to, "safe");
  return safe && safe.path.length > 1 ? { safe, fastest: route(g, from, to, "fastest") } : null;
}
