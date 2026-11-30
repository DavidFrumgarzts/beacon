// Trips saved for no signal. While she's online, "Tonight I'm going to X" saves the streets around her
// hotel and X, the areas to avoid, and both routes. With no signal, the way back is worked out from the saved
// streets only (no network). Streets and places: © OpenStreetMap contributors (ODbL).
import { buildGraph, markDanger, route, pack, unpack, directionTo } from "../../js/walkroute.js";
import { boxFor } from "../../js/trip.js";
import { areasFor, TEAM_AREAS } from "../../js/areas.js";
import { researchedAreas } from "./areasearch.js";
import { overpass } from "./places.js";
import { loadZones, zonesAround } from "./unsafezones.js";
import { ringsOf, crosses } from "../../js/unsafe.js";

const TRIP = "beacon.trip", GRAPH = "beacon.trip.graph", MINE = "beacon.myAreas";
const read = (k) => { try { return JSON.parse(localStorage.getItem(k)); } catch { return null; } };
const write = (k, v) => { try { localStorage.setItem(k, typeof v === "string" ? v : JSON.stringify(v)); return true; } catch { return false; } };

export const savedTrip = () => read(TRIP);
export const myAreas = () => read(MINE) || [];
const ringsNow = (city) => areasFor(city, new Date().getHours(), myAreas(), TEAM_AREAS, researchedAreas(city));
// Routes are walked later than they're planned, so they avoid every area of the night, whatever its hours,
// and the red zones from police data around the places on the route (unsafezones.js).
const ringsAllNight = (city, near = []) => [...areasFor(city, null, myAreas(), TEAM_AREAS, researchedAreas(city)), ...near.flatMap((p) => zonesAround(p))];
let graph = null;
const savedGraph = () => (graph ??= (() => { const s = localStorage.getItem(GRAPH); try { return s ? unpack(s) : null; } catch { return null; } })());

// Finds a named place near `near` ([lat,lng]) with OpenStreetMap's Nominatim. Returns {name, at} or null.
// nearOnly: only places inside the box around her (for text that only might be a place).
export async function findPlace(name, near, city = "", nearOnly = false) {
  const d = 0.25, vb = `${near[1] - d},${near[0] + d},${near[1] + d},${near[0] - d}`;
  const url = `https://nominatim.openstreetmap.org/search?format=jsonv2&limit=1&accept-language=en&viewbox=${vb}${nearOnly ? "&bounded=1" : ""}&q=${encodeURIComponent(nearOnly || !city ? name : `${name}, ${city}`)}`;
  try {
    const hit = (await (await fetch(url, { signal: AbortSignal.timeout(10000) })).json())[0];
    return hit ? { name: hit.name || name, at: [+hit.lat, +hit.lon] } : null;
  } catch { return null; }
}

async function streets(box) {
  // Streets, plus parks and big lawns for the "quiet after dark" note (walkroute.js quietBits).
  const b = box.join(","), q = `[out:json][timeout:60];(way["highway"](${b});way["leisure"="park"](${b});way["landuse"="grass"](${b}););out geom tags;`;
  return (await overpass(q, 70000))?.elements ?? null;
}

// Saves a trip: home = her hotel if known, else where she is now. onStep(text) reports progress in plain words.
// Returns the saved trip, or {error: "place" | "streets" | "route" | "storage"}.
export async function planTrip({ from, hotel, place, city, countryCode = "" }, onStep = () => {}) {
  const home = hotel || from;
  onStep(`Saving the streets between ${hotel ? "your hotel" : "here"} and ${place.name}…`);
  const [ways] = await Promise.all([streets(boxFor(home, place.at)), loadZones(home, countryCode), loadZones(place.at, countryCode)]);
  if (!ways) return { error: "streets" };
  const g = buildGraph(ways, ringsAllNight(city, [home, place.at]).flatMap(ringsOf));
  const there = route(g, home, place.at, "safe"), back = route(g, place.at, home, "safe");
  if (!there || !back) return { error: "route" };
  const trip = { place, home, homeIsHotel: !!hotel, city, there, back, fastestBack: route(g, place.at, home, "fastest"), savedAt: Date.now() };
  if (!write(GRAPH, pack(g)) || !write(TRIP, trip)) return { error: "storage" };
  graph = g;
  return trip;
}

// A walking route from where she is to a place she typed, around the areas to avoid: {route, fastest, to}
// or {error: "streets" | "route"}. Shown on the map; it does not replace her saved trip.
// Fast first: a ready-made walking route from OpenStreetMap's router (about a second). If no area to avoid lies
// on it, that's the answer (marked quick: Beacon didn't pick its streets). Only when it crosses one does Beacon
// download the streets and work out its own way around, which takes much longer.
const FOOT = "https://routing.openstreetmap.de/routed-foot/route/v1/foot";
async function quickRoute(from, to) {
  try {
    const d = await (await fetch(`${FOOT}/${from[1]},${from[0]};${to[1]},${to[0]}?overview=full&geometries=geojson&steps=true`, { signal: AbortSignal.timeout(7000) })).json();
    const r = d.routes?.[0];
    if (d.code !== "Ok" || !r?.geometry?.coordinates?.length) return null;
    const metres = Math.round(r.distance);
    return { quick: true, path: r.geometry.coordinates.map(([lng, lat]) => [lat, lng]), metres, minutes: Math.max(1, Math.round(metres / 80)), dangerMetres: 0,
      steps: (r.legs?.[0]?.steps || []).filter((x) => x.name && x.distance > 15).map((x) => ({ name: x.name, m: Math.round(x.distance) })), quiet: { unlit: 0, underpass: 0, park: 0 } };
  } catch { return null; }
}
export async function routeTo({ from, place, city, countryCode = "" }) {
  const [quick] = await Promise.all([quickRoute(from, place.at), loadZones(from, countryCode), loadZones(place.at, countryCode)]);
  if (quick && !ringsAllNight(city, [from, place.at]).some((z) => crosses(quick.path, z))) return { route: quick, fastest: null, to: place };
  const [ways] = await Promise.all([streets(boxFor(from, place.at))]);
  if (!ways) return { error: "streets" };
  const g = buildGraph(ways, ringsAllNight(city, [from, place.at]).flatMap(ringsOf));
  // An address often sits on a bit of path joined to nothing (inside a building, a courtyard): both ends snap to the
  // main street network, so there is always a way between them.
  const snap = onMainStreets(g), a = snap(from), b = snap(place.at);
  const safe = a && b && route(g, a, b, "safe");
  if (!safe || safe.path.length < 2) return { error: "route" };
  return { route: safe, fastest: route(g, a, b, "fastest"), to: place };
}
// Returns p => the nearest point to p on the biggest connected set of streets in g (or null if g is empty).
function onMainStreets(g) {
  const comp = new Int32Array(g.nodes.length).fill(-1);
  let main = -1, mainSize = 0;
  for (let i = 0; i < g.nodes.length; i++) {
    if (comp[i] >= 0 || !g.adj[i].length) continue;
    let size = 0; const stack = [i]; comp[i] = i;
    while (stack.length) { const v = stack.pop(); size++; for (const e of g.adj[v]) if (comp[e[0]] < 0) { comp[e[0]] = i; stack.push(e[0]); } }
    if (size > mainSize) { mainSize = size; main = i; }
  }
  return (p) => {
    let best = null, bd = Infinity;
    for (let i = 0; i < g.nodes.length; i++) { if (comp[i] !== main) continue; const d = Math.hypot(g.nodes[i][0] - p[0], (g.nodes[i][1] - p[1]) * Math.cos((p[0] * Math.PI) / 180)); if (d < bd) { bd = d; best = g.nodes[i]; } }
    return best;
  };
}

// The way back from `at`, using only what's saved: {route, fastest}, {arrived} within 60 m,
// {direction, partial:true} off the saved streets, or null when no trip is saved.
export function wayBack(at) {
  const trip = savedTrip(), g = savedGraph();
  if (!trip) return null;
  if (directionTo(at, trip.home).metres < 60) return { arrived: true, trip };
  const safe = g && route(g, at, trip.home, "safe");
  // Off the saved streets (more than ~150 m from any of them): direction and distance only.
  if (!safe || safe.path.length < 2 || nearestStreetM(g, at) > 150) return { direction: directionTo(at, trip.home), partial: true, trip };
  return { route: safe, fastest: route(g, at, trip.home, "fastest"), trip };
}
function nearestStreetM(g, at) {
  let best = Infinity;
  for (const n of g.nodes) { const d = Math.hypot((n[0] - at[0]) * 111320, (n[1] - at[1]) * 111320 * Math.cos((at[0] * Math.PI) / 180)); if (d < best) best = d; }
  return best;
}

// She marks an area (ring of [lat,lng]); the saved routes are worked out again around it.
export function addMyArea(ring) {
  const mine = [...myAreas(), { name: "Marked by you", ring }];
  write(MINE, mine);
  rerouteTrip();
  return mine;
}
// Works the saved routes out again around the current areas (after she marks one, or new police data arrives).
export function rerouteTrip() {
  const trip = savedTrip(), g = savedGraph();
  if (trip && g) {
    markDanger(g, ringsAllNight(trip.city, [trip.home, trip.place.at]).flatMap(ringsOf));
    const updated = { ...trip, there: route(g, trip.home, trip.place.at, "safe") || trip.there, back: route(g, trip.place.at, trip.home, "safe") || trip.back, fastestBack: route(g, trip.place.at, trip.home, "fastest") };
    write(GRAPH, pack(g)); write(TRIP, updated);
  }
}
// The areas that can text her people (Beacon's list + hers). Police-data zones are separate: zonesAround().
export const areasNow = (city) => ringsNow(city);
// Every area of the night, whatever the hour now: what Ask Beacon lists when she asks which areas to avoid.
export const areasAllNight = (city) => areasFor(city, null, myAreas(), TEAM_AREAS, researchedAreas(city));
export const tripGraph = () => savedGraph();
