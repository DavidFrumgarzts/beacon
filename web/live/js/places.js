// One pin per real place: OpenStreetMap often has the same police station or hospital twice, up to ~100 m apart.
export const oneEach = (places) => places.reduce((kept, x) => (kept.some((k) => k.kind === x.kind && meters(k, x) < 150) ? kept : [...kept, x]), []);

// Zoomed out, the map shows only the n closest of each kind (police, hospital, pharmacy) instead of a pile of pins.
export function nearestPerKind(places, at, n) {
  if (!at) return places;
  const byKind = new Map();
  for (const x of [...places].sort((a, b) => meters(at, a) - meters(at, b))) {
    const kept = byKind.get(x.kind) || [];
    if (kept.length < n) byKind.set(x.kind, [...kept, x]);
  }
  return places.filter((x) => byKind.get(x.kind)?.includes(x));
}

// Real places to get help near you, from OpenStreetMap: police stations, hospitals and pharmacies.
// Fetched once while online (one Overpass query), then saved in this browser so they still show with no signal.
// Data © OpenStreetMap contributors (ODbL).

const KEY = "beacon.live.places";
// Public Overpass servers are often busy or hang without answering.
export const OVERPASS = ["https://overpass-api.de/api/interpreter", "https://maps.mail.ru/osm/tools/overpass/api/interpreter", "https://overpass.private.coffee/api/interpreter"];

// Asks every Overpass server at once and returns the first good answer (the JSON), or null when none answers
// within timeoutMs. Asking them in turn made her wait out each hanging server's timeout before the next one
// was even tried. The requests still running when one answers are cancelled.
export async function overpass(query, timeoutMs, doFetch = fetch) {
  const stop = new AbortController();
  const ask = async (url) => {
    const signal = AbortSignal.any ? AbortSignal.any([stop.signal, AbortSignal.timeout(timeoutMs)]) : AbortSignal.timeout(timeoutMs);
    const res = await doFetch(url, { method: "POST", body: "data=" + encodeURIComponent(query), headers: { "Content-Type": "application/x-www-form-urlencoded" }, signal });
    if (!res.ok) throw new Error("busy");
    const data = await res.json();
    // A server that ran out of time says so in "remark" and sends an empty list: not an answer.
    if (!Array.isArray(data?.elements) || (data.remark && !data.elements.length)) throw new Error("no answer");
    return data;
  };
  try { return await Promise.any(OVERPASS.map(ask)); } catch { return null; } finally { stop.abort(); }
}

// Used only in Manhattan, when no server answers and nothing is saved yet: police precincts and big emergency hospitals.
// Hand-made from public addresses; positions are approximate (within about a block).
const MANHATTAN = { lat: 40.758, lng: -73.9855 };
export const STARTER = [
  ["NYPD Times Square Substation", "police", 40.7569, -73.9861], ["Midtown South Precinct", "police", 40.7540, -73.9952], ["Midtown North Precinct", "police", 40.7655, -73.9862],
  ["1st Precinct", "police", 40.7202, -74.0074], ["5th Precinct", "police", 40.7163, -73.9975], ["6th Precinct", "police", 40.7343, -74.0055],
  ["7th Precinct", "police", 40.7163, -73.9836], ["9th Precinct", "police", 40.7265, -73.9878], ["10th Precinct", "police", 40.7433, -73.9985],
  ["13th Precinct", "police", 40.7363, -73.9826], ["17th Precinct", "police", 40.7563, -73.9705], ["19th Precinct", "police", 40.7666, -73.9632],
  ["20th Precinct", "police", 40.7843, -73.9752], ["Central Park Precinct", "police", 40.7826, -73.9637], ["24th Precinct", "police", 40.7966, -73.9681],
  ["Mount Sinai West", "hospital", 40.7699, -73.9866], ["Bellevue Hospital", "hospital", 40.7392, -73.9754], ["NYU Langone Hospital", "hospital", 40.7421, -73.9739],
  ["Lenox Hill Hospital", "hospital", 40.7738, -73.9606], ["NewYork-Presbyterian / Weill Cornell", "hospital", 40.7648, -73.9540],
  ["Mount Sinai Hospital", "hospital", 40.7900, -73.9526], ["NewYork-Presbyterian Lower Manhattan", "hospital", 40.7104, -74.0052],
].map(([name, kind, lat, lng]) => ({ name, kind, lat, lng, hours: "", open24h: true, approximate: true }));

const KIND = { police: "police", hospital: "hospital", pharmacy: "pharmacy" };

// Distance in metres between two {lat, lng} points.
export function meters(a, b) {
  const R = 6371000, toRad = (d) => (d * Math.PI) / 180;
  const dLat = toRad(b.lat - a.lat), dLng = toRad(b.lng - a.lng);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(toRad(a.lat)) * Math.cos(toRad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return Math.round(2 * R * Math.asin(Math.sqrt(h)));
}

export function saved() {
  try { return JSON.parse(localStorage.getItem(KEY)) || null; } catch { return null; }
}

// Places around `at` ({lat, lng}). Uses the saved list when it already covers this spot (within 1.5 km of where it was fetched).
export async function placesAround(at) {
  const cached = saved();
  if (cached && meters(cached.center, at) < 1500) return cached.places;
  const query = `[out:json][timeout:20];(nwr["amenity"~"^(police|hospital|pharmacy)$"](around:2500,${at.lat},${at.lng}););out center 300;`;
  try {
    const data = await overpass(query, 25000);
    if (!data) throw new Error("no server answered");
    const places = data.elements
      .map((e) => ({ name: e.tags?.name, kind: KIND[e.tags?.amenity], lat: e.lat ?? e.center?.lat, lng: e.lon ?? e.center?.lon, hours: e.tags?.opening_hours || "" }))
      .filter((p) => p.name && p.kind && p.lat != null)
      .map((p) => ({ ...p, open24h: p.kind !== "pharmacy" || /24\/7/.test(p.hours) }));
    try { localStorage.setItem(KEY, JSON.stringify({ center: at, savedAt: Date.now(), places })); } catch { /* storage full: keep going */ }
    return places;
  } catch {
    // Offline or servers busy: the last saved list, unless it's from another city.
    if (cached?.places?.length && meters(cached.center, at) < FAR) return cached.places;
    return meters(at, MANHATTAN) < 15000 ? STARTER : []; // the hand-made list only covers Manhattan
  }
}

// Saved places further than this aren't "near you": they are from the last city, kept on the device until the
// new city's places arrive. Beacon never sends her to a hospital in the city she left.
export const FAR = 50000;
// The nearest open place to get help: police or hospital first (always open), else a 24-hour pharmacy.
export function nearest(places, at, kinds = ["police", "hospital", "pharmacy"]) {
  return places
    .filter((p) => kinds.includes(p.kind) && p.open24h)
    .map((p) => ({ ...p, meters: meters(at, p) }))
    .filter((p) => p.meters < FAR)
    .sort((a, b) => a.meters - b.meters)[0] || null;
}
