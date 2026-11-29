// Areas to avoid at night for the city she's in, from the researchAreas function (backend/functions: Wikivoyage's
// "Stay safe" and UK government travel advice, read by the free AI, every area backed by an exact quote; then one
// Google Search lookup per city for what is reported there in its own language; all found on OpenStreetMap and
// cached for everyone). Saved on this phone per city, so routes and the map use them with no signal.
import { firebase, signedIn, SDK } from "../../js/firebase.js";
import { needsAreaResearch } from "../../js/arearesearch.js";

const key = (city) => `beacon.areas.${String(city).toLowerCase().replace(/[^a-z0-9]+/g, "-")}`;
const read = (k) => { try { return JSON.parse(localStorage.getItem(k)); } catch { return null; } };
const write = (k, v) => { try { localStorage.setItem(k, JSON.stringify(v)); } catch { /* full */ } };

// Bumped when the server learns a new source, so every phone asks again instead of waiting out its 14 days.
const V = 5; // 2: Google Search for cities the free sources say nothing about; 3: after the search was made reliable
export const researchedAreas = (city) => (city ? read(key(city))?.areas || [] : []);
export const areaState = { researching: false };
const busy = new Set(); // cities being asked about right now (she may change city while one is still running)

async function callable() {
  const fb = await firebase();
  if (!fb?.appCheck || !(await signedIn())) return null;
  const { getFunctions, httpsCallable } = await import(`${SDK}/firebase-functions.js`);
  return httpsCallable(getFunctions(fb.app, "us-central1"), "researchAreas", { timeout: 200000 });
}

// Once per city every 14 days, online. onChange() redraws; the map listens for "beacon-areas".
export async function researchAreas(city, country, onChange = () => {}) {
  if (!city || !country || busy.has(key(city))) return;
  const k = key(city), was = read(k), saved = was?.v === V ? was : was && { areas: was.areas };
  if (!needsAreaResearch(saved, Date.now(), navigator.onLine)) return;
  busy.add(k); areaState.researching = true; onChange();
  write(k, { savedAt: 0, areas: [], ...saved, v: V, triedAt: Date.now() });
  try {
    const call = await callable().catch(() => null);
    const res = call && (await call({ city, country }).catch(() => null));
    const d = res?.data;
    // A partial answer (Google Search didn't run) is shown but not kept for 14 days: asked again in an hour.
    if (Array.isArray(d?.areas)) write(k, { v: V, savedAt: d.partial ? saved?.savedAt || 0 : Date.now(), areas: d.areas.length || !d.partial ? d.areas : saved?.areas || [], triedAt: Date.now() });
  } catch { /* offline or Firebase off: tried again in an hour */ } finally { busy.delete(k); areaState.researching = busy.size > 0; onChange(); dispatchEvent(new Event("beacon-areas")); }
}
