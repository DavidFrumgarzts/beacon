// "Beacon found your booking": booking text (Gmail, the sample, or pasted) -> hotel on the map, hospitals around it,
// the drive to the nearest one, and the 30-minute warning. The booking is kept in this browser only.
import { askAi } from "../../js/ai.js";
import { bookingPrompt, BOOKING_SCHEMA, readBooking, readBookingPlain, hospitalWarning, SAMPLE_BOOKING } from "../../js/booking.js";
import { hospitalsAround, saveHospitalDrive } from "./drive.js";
import { scanStay } from "./city.js";

const KEY = "beacon.booking";
export const savedBooking = () => { try { return JSON.parse(localStorage.getItem(KEY)); } catch { return null; } };

async function geocode(q) {
  try {
    const r = await fetch(`https://nominatim.openstreetmap.org/search?format=jsonv2&limit=1&addressdetails=1&accept-language=en&q=${encodeURIComponent(q)}`, { signal: AbortSignal.timeout(10000) });
    const hit = (await r.json())[0];
    // exact: a street or a named place was found, not just the town. Home's house only leads to an exact place.
    return hit ? { lat: +hit.lat, lng: +hit.lon, countryCode: hit.address?.country_code || "", exact: !!hit.address?.road || hit.place_rank >= 26 } : null;
  } catch { return null; }
}

// "Type my address" (the "Where are you staying?" screen): the same check for an address she types herself,
// her home or her hotel. No AI reads anything: the address goes straight to the map search.
// picked: the suggestion she tapped ({at: [lat,lng], countryCode}); its exact spot is used and nothing is looked up again.
// Returns the same shape as checkBooking, or {error: "not-found"}.
export async function checkAddress(address, onStep = () => {}, picked = null) {
  const typed = String(address || "").trim().slice(0, 200);
  onStep("Finding your address on the map…", 1);
  const at = picked ? { lat: picked.at[0], lng: picked.at[1], countryCode: picked.countryCode || "", exact: true } : await geocode(typed);
  if (!at) return { error: "not-found" };
  onStep("Looking for hospitals around it…", 2);
  const hospitals = await hospitalsAround(at);
  onStep(hospitals?.length ? "Checking the drive to the nearest hospitals…" : "Finishing up…", 3);
  const nearest = hospitals?.length ? await saveHospitalDrive(at, hospitals, { save: true }) : null;
  const warning = hospitalWarning(nearest && { name: nearest.name, minutes: nearest.minutes }, { failed: hospitals === null, found: hospitals?.length || 0 });
  const result = { booking: { hotel: typed, address: typed, city: "", country: "" }, typed: true, exact: at.exact, at: [at.lat, at.lng], countryCode: at.countryCode, hospitals: hospitals ? hospitals.slice(0, 20) : null, nearest, warning, aiSource: null, sample: false, savedAt: Date.now() };
  try { localStorage.setItem(KEY, JSON.stringify(result)); } catch { /* full */ }
  scanStay(at); // its city's areas to avoid, saved before she gets there
  return result;
}

// onStep(text, stage) reports progress; stage 0 reading, 1 map, 2 hospitals, 3 drive. Returns {booking, at, hospitals, nearest, warning} or {error: "no-ai"|"unreadable"|"not-found"}.
export async function checkBooking(text, onStep = () => {}) {
  onStep("Reading the booking…", 0);
  // The sample is only a demo: it is never saved as her hotel, and its hospital drive isn't kept.
  const sample = text === SAMPLE_BOOKING;
  const ai = await askAi(bookingPrompt(text), { feature: sample ? "bookingSample" : "booking", schema: BOOKING_SCHEMA }); // real booking emails stay on this computer
  const booking = (ai && readBooking(ai.text)) || readBookingPlain(text); // without AI: a plain reading
  if (!booking) return { error: ai ? "unreadable" : "no-ai" };
  onStep(`Finding ${booking.hotel} on the map…`, 1);
  const place = [booking.address, booking.city, booking.country].filter(Boolean).join(", ");
  let at = await geocode(place);
  if (!at) { at = await geocode(`${booking.city}, ${booking.country}`); if (at) at.exact = false; } // only the middle of the town
  if (!at) return { error: "not-found", booking };
  onStep("Looking for hospitals around it…", 2);
  const hospitals = await hospitalsAround(at);
  onStep(hospitals?.length ? "Checking the drive to the nearest hospitals…" : "Finishing up…", 3);
  const nearest = hospitals?.length ? await saveHospitalDrive(at, hospitals, { save: !sample }) : null;
  const warning = hospitalWarning(nearest && { name: nearest.name, minutes: nearest.minutes }, { failed: hospitals === null, found: hospitals?.length || 0 });
  const result = { booking, exact: at.exact, at: [at.lat, at.lng], countryCode: at.countryCode, hospitals: hospitals ? hospitals.slice(0, 20) : null, nearest, warning, aiSource: ai?.source || null, sample, savedAt: Date.now() };
  if (!sample) { try { localStorage.setItem(KEY, JSON.stringify(result)); } catch { /* full */ } scanStay(at); }
  return result;
}
