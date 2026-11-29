// Official police crime data, free and keyless, for the red zones on Beacon live's map. Pure: builds the
// request URLs and reads the replies; live/js/unsafezones.js fetches. Cities without an adapter get no crime
// layer (Beacon never makes one up).
//   - New York: NYPD Complaint Data (NYC Open Data, Socrata SODA API, no app token for low volume).
//     Current year 5uac-w243 + historic qgea-i56i, so a 12-month window spans both.
//   - Chicago, San Francisco and Seattle: each city's own police incident feed (Socrata, like New York's),
//     checked on 2026-11-29. Los Angeles isn't here: its public feed stopped in December 2024. Austin isn't
//     either: its feed has no positions.
//   - England, Wales and Northern Ireland: data.police.uk street-level crimes (Open Government Licence v3.0).
//     Locations are snapped to anonymous points and dates are month only (no time of day).
// Kept to street crime: robbery, felony assault and grand larceny from the person (NYC, outdoors, 18:00-06:00);
// robbery, violent crime and theft from the person (UK); robbery, aggravated assault, pickpocketing and purse
// snatching at night (the other US cities; outdoors only where the feed says where). Sexual offences are left out on purpose (victims' privacy).

export const NYC = { box: [40.49, -74.27, 40.92, -73.68], datasets: ["5uac-w243", "qgea-i56i"],
  page: "https://data.cityofnewyork.us/Public-Safety/NYPD-Complaint-Data-Current-Year-To-Date-/5uac-w243" };
export const UK = { box: [49.8, -8.7, 55.85, 1.8], categories: ["robbery", "violent-crime", "theft-from-the-person"],
  page: "https://data.police.uk/data/", licence: "Open Government Licence v3.0" };

// US cities with a Socrata feed. date/lat/lng/kind are the feed's column names; crimes is its street-crime filter.
// textCoords: the feed keeps positions as text (Seattle writes "REDACTED" in some), so they are compared as text.
export const US_CITIES = {
  chicago: { name: "Chicago", box: [41.64, -87.94, 42.03, -87.52], url: "https://data.cityofchicago.org/resource/ijzp-q8t2.json",
    date: "date", lat: "latitude", lng: "longitude", kind: "primary_type",
    crimes: "(primary_type='ROBBERY' OR (primary_type in('ASSAULT','BATTERY') AND description like 'AGG%') OR (primary_type='THEFT' AND description in('POCKET-PICKING','PURSE-SNATCHING')))"
      + " AND domestic=false AND location_description in('STREET','SIDEWALK','ALLEY','PARK PROPERTY','PARKING LOT / GARAGE (NON RESIDENTIAL)','CTA PLATFORM','CTA STATION','CTA BUS STOP','CTA TRAIN','CTA BUS')",
    page: "https://data.cityofchicago.org/Public-Safety/Crimes-2001-to-Present/ijzp-q8t2" },
  sf: { name: "San Francisco", box: [37.70, -122.52, 37.84, -122.35], url: "https://data.sf.gov/resource/wg3w-h783.json",
    date: "incident_datetime", lat: "latitude", lng: "longitude", kind: "incident_subcategory",
    crimes: "((incident_category='Robbery' AND incident_subcategory!='Robbery - Commercial' AND incident_subcategory!='Robbery - Residential') OR incident_subcategory='Aggravated Assault' OR incident_subcategory like 'Larceny Theft - P%')",
    page: "https://data.sf.gov/Public-Safety/Police-Department-Incident-Reports-2018-to-Present/wg3w-h783" },
  seattle: { name: "Seattle", box: [47.49, -122.44, 47.74, -122.23], url: "https://data.seattle.gov/resource/tazs-3rd5.json",
    date: "offense_date", lat: "latitude", lng: "longitude", kind: "nibrs_offense_code_description", textCoords: true,
    crimes: "(offense_sub_category in('ROBBERY','AGGRAVATED ASSAULT') OR nibrs_offense_code_description in('Pocket-picking','Purse-snatching'))",
    page: "https://data.seattle.gov/Public-Safety/SPD-Crime-Data-2008-Present/tazs-3rd5" },
};

const inBox = ([lat, lng], [s, w, n, e]) => lat >= s && lat <= n && lng >= w && lng <= e;

// Which adapter covers this point: "nyc", a US_CITIES id, "uk" or null. countryCode (ISO, lower case) guards the UK box
// against Ireland and northern France, which it also covers.
export function sourceFor(at, countryCode = "") {
  if (inBox(at, NYC.box)) return "nyc";
  for (const [id, c] of Object.entries(US_CITIES)) if (inBox(at, c.box)) return id;
  if (countryCode === "gb" && inBox(at, UK.box)) return "uk";
  return null;
}

// A square of about `km` around a point: [south, west, north, east].
export function boxAround([lat, lng], km = 3) {
  const dLat = km / 111.32, dLng = km / (111.32 * Math.cos((lat * Math.PI) / 180));
  return [lat - dLat, lng - dLng, lat + dLat, lng + dLng].map((x) => +x.toFixed(5));
}

const day = (d) => d.toISOString().slice(0, 10);
// SODA URLs for street crime at night inside `box` since `since` (Date): one per dataset.
export function nycUrls(box, since) {
  const [s, w, n, e] = box;
  const where = "(ofns_desc in('ROBBERY','FELONY ASSAULT') OR pd_desc like 'LARCENY,GRAND FROM PERSON%' OR pd_desc='LARCENY,GRAND PERSON,NECK CHAI')"
    + " AND loc_of_occur_desc!='INSIDE' AND (cmplnt_fr_tm>='18:00:00' OR cmplnt_fr_tm<'06:00:00')"
    + ` AND latitude between ${s} and ${n} AND longitude between ${w} and ${e} AND cmplnt_fr_dt>='${day(since)}'`;
  const q = new URLSearchParams({ $select: "latitude,longitude,ofns_desc", $where: where, $limit: "20000" });
  return NYC.datasets.map((d) => `https://data.cityofnewyork.us/resource/${d}.json?${q}`);
}

const NYC_KIND = { ROBBERY: "robbery", "FELONY ASSAULT": "assault", "GRAND LARCENY": "theft" };
// SODA rows -> [{lat, lng, kind}]. Rows without a usable position are dropped.
export function parseNyc(rows) {
  if (!Array.isArray(rows)) return [];
  return rows.map((r) => ({ lat: +r.latitude, lng: +r.longitude, kind: NYC_KIND[r.ofns_desc] || "other" }))
    .filter((p) => Number.isFinite(p.lat) && Number.isFinite(p.lng) && p.lat !== 0);
}

// The newest report date in a US city's feed (they publish with a lag of days to weeks).
export const cityLatestUrl = (id) => `${US_CITIES[id].url}?${new URLSearchParams({ $select: `max(${US_CITIES[id].date}) as d` })}`;
// Street crime at night inside `box` since `since` (Date), as rows of {lat, lng, k}.
export function cityUrl(id, box, since) {
  const c = US_CITIES[id], [s, w, n, e] = box;
  // Text compares character by character: "-122.31" sorts before "-122.36", so west and east swap.
  const inside = c.textCoords ? `${c.lat} between '${s}' and '${n}' AND ${c.lng} between '${e}' and '${w}'` : `${c.lat} between ${s} and ${n} AND ${c.lng} between ${w} and ${e}`;
  const where = `${c.crimes} AND (date_extract_hh(${c.date})>=18 OR date_extract_hh(${c.date})<6) AND ${inside} AND ${c.date}>='${day(since)}'`;
  return `${c.url}?${new URLSearchParams({ $select: `${c.lat} as lat,${c.lng} as lng,${c.kind} as k`, $where: where, $limit: "20000" })}`;
}
// Rows from cityUrl -> [{lat, lng, kind}]. Rows without a usable position ("REDACTED") are dropped.
export function parseCity(rows) {
  if (!Array.isArray(rows)) return [];
  return rows.map((r) => ({ lat: +r.lat, lng: +r.lng, kind: /robb/i.test(r.k) ? "robbery" : /assault|battery/i.test(r.k) ? "assault" : "theft" }))
    .filter((p) => Number.isFinite(p.lat) && Number.isFinite(p.lng) && p.lat !== 0);
}

// data.police.uk: one URL per category and month (YYYY-MM), for the 1-mile circle around `at`.
export function ukUrls([lat, lng], months) {
  return UK.categories.flatMap((c) => months.map((m) => `https://data.police.uk/api/crimes-street/${c}?lat=${lat.toFixed(5)}&lng=${lng.toFixed(5)}&date=${m}`));
}
// The `n` months up to the latest one published ("2026-09" -> ["2026-09", "2026-08", "2026-07"]).
export function lastMonths(latest, n = 3) {
  let [y, m] = latest.split("-").map(Number);
  const out = [];
  for (let i = 0; i < n; i++) { out.push(`${y}-${String(m).padStart(2, "0")}`); if (--m === 0) { m = 12; y--; } }
  return out;
}
// Snap points named after a kind of place, not a street ("On or near Nightclub", "On or near Parking Area").
const GENERIC = /\/|\b(area|supermarket|nightclub|petrol station|police station|hospital|theatre|hall|centre|building|subway|open space|bus station|train station|shopping)\b/i;
const UK_KIND = { robbery: "robbery", "violent-crime": "assault", "theft-from-the-person": "theft" };
// data.police.uk rows -> [{lat, lng, kind, street}]. "On or near The Cut" -> "The Cut".
export function parseUk(rows) {
  if (!Array.isArray(rows)) return [];
  return rows.map((r) => ({ lat: +r.location?.latitude, lng: +r.location?.longitude, kind: UK_KIND[r.category] || "other",
    street: ukStreet(r.location?.street?.name) }))
    .filter((p) => Number.isFinite(p.lat) && Number.isFinite(p.lng) && p.lat !== 0);
}

function ukStreet(name) {
  const s = String(name || "").replace(/^On or near\s+/i, "").trim();
  return GENERIC.test(s) ? "" : s;
}

// How each source is described on a zone.
export function describe(src, { latest = "" } = {}) {
  if (src === "nyc") return { origin: "Police data", period: "last 12 months", night: true, source: NYC.page };
  if (US_CITIES[src]) return { origin: "Police data", period: "last 12 months", night: true, source: US_CITIES[src].page };
  return { origin: "Police data", period: "last 3 months", night: false, source: UK.page, licence: UK.licence, latest };
}
