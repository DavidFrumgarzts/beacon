// Areas to avoid at night, for routes and the map. Three sources:
//   - Beacon's list (TEAM_AREAS): written by the team for the demo cities, each with when it applies, why, and a
//     published source. It names real places, so an entry only ships once David has reviewed it (reviewed: true).
//   - Her own marks: drawn on the map in the live app, kept only on her phone, passed in as `mine`.
//   - Researched for her city from the web (js/arearesearch.js: official advice, news, police, travelers' posts),
//     each with at least 2 sources, passed in as `researched` ("Reported online").
// Rings are [[lat, lng], ...].
import { meters, inside } from "./walkroute.js";

export const TEAM_AREAS = [
  {
    id: "rio-lapa-invalidos", city: "Rio de Janeiro", name: "Rua dos Inválidos",
    // Traced from OpenStreetMap: the same outline as iPhone's RioStreets.swift.
    ring: [[-22.90833, -43.18581], [-22.90941, -43.18545], [-22.91009, -43.18521], [-22.91078, -43.18497], [-22.91120, -43.18484], [-22.91130, -43.18522], [-22.91088, -43.18535], [-22.91021, -43.18559], [-22.90951, -43.18583], [-22.90843, -43.18619]],
    fromHour: 23, toHour: 5, why: "Robberies of tourists reported in Lapa; the side streets empty out after the bars close.",
    source: "https://safetravel.govt.nz/print/brazil", reviewed: false,
  },
  {
    id: "jaipur-nahargarh-road", city: "Jaipur", name: "Nahargarh Fort road",
    ring: [[26.9262, 75.8118], [26.9262, 75.8142], [26.9380, 75.8170], [26.9380, 75.8140]],
    fromHour: 19, toHour: 6, why: "Isolated after dark: a quiet hill road. Visit in daylight or go by taxi.",
    source: "https://way4i.com/tourist-safety-guides-2027/jaipur-india-tourist-safety-2027/", reviewed: true,
  },
  {
    id: "jaipur-sindhi-camp", city: "Jaipur", name: "Around Sindhi Camp bus stand",
    ring: [[26.9215, 75.7985], [26.9215, 75.8020], [26.9245, 75.8020], [26.9245, 75.7985]],
    fromHour: 22, toHour: 5, why: "Pickpocketing and touts reported around the bus stand late at night.",
    source: "https://way4i.com/tourist-safety-guides-2027/jaipur-india-tourist-safety-2027/", reviewed: false,
  },
];

// Does the area apply at this hour (0-23)? Hours can run past midnight (22 to 5). 0 to 24 = all day.
export function activeAt(area, hour) {
  const { fromHour: a, toHour: b } = area;
  if (a === b || (a === 0 && b === 24)) return true;
  return a < b ? hour >= a && hour < b : hour >= a || hour < b;
}

// The areas that apply in this city at this hour (hour null = all of them, for routes walked later that night),
// plus the ones she marked (always).
export function areasFor(city, hour, mine = [], list = TEAM_AREAS, researched = []) {
  const c = String(city || "").toLowerCase();
  const team = list.filter((a) => a.reviewed && a.city.toLowerCase() === c && (hour == null || activeAt(a, hour)))
    .map((a) => ({ name: a.name, ring: a.ring, why: a.why, source: a.source, origin: "Beacon's list", fromHour: a.fromHour, toHour: a.toHour }));
  const web = researched.filter((a) => hour == null || activeAt(a, hour))
    .map((a) => ({ name: a.name, ring: seen(a.ring), why: a.why, sources: a.sources, official: !!a.official, origin: "Reported online", fromHour: a.fromHour, toHour: a.toHour }));
  return [...team, ...web, ...mine.map((m) => ({ name: m.name || "Marked by you", ring: m.ring, origin: "Marked by you" }))];
}

// A street corner or one address comes back from the map search as a shape a few metres wide: too small to see
// on the map or to walk around. Anything under 100 m across becomes an eight-sided area 120 m around its middle.
export function seen(ring) {
  const lat = ring.reduce((t, p) => t + p[0], 0) / ring.length, lng = ring.reduce((t, p) => t + p[1], 0) / ring.length;
  if (Math.max(...ring.map((p) => meters([lat, lng], p))) >= 50) return ring;
  const dLat = 120 / 110540, dLng = 120 / (111320 * Math.cos((lat * Math.PI) / 180));
  return Array.from({ length: 8 }, (_, i) => { const t = (i * Math.PI) / 4; return [+(lat + dLat * Math.cos(t)).toFixed(6), +(lng + dLng * Math.sin(t)).toFixed(6)]; });
}

// The areas as plain lines for Ask Beacon, nearest first: "Name: you are inside it now" or how far it is.
// at = [lat, lng] or null (then no distances). The distance is to the area's nearest corner.
export function areaLines(areas, at, max = 6) {
  const far = (m) => (m < 1000 ? `${Math.round(m / 10) * 10} m` : `${(m / 1000).toFixed(1)} km`);
  return areas
    .map((a) => ({ name: a.name, in: !!at && inside(at, a.ring), m: at ? Math.min(...a.ring.map((p) => meters(at, p))) : 0 }))
    .filter((a) => a.m < 20000) // a place the map search put in another town isn't "here"
    .sort((a, b) => b.in - a.in || a.m - b.m)
    .slice(0, max)
    .map((a) => (a.in ? `${a.name}: you are inside it now` : at ? `${a.name}: ${far(a.m)} away` : a.name));
}

