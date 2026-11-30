// Where she's staying, and what the house on Home's bar does with it. Pure logic; live/js/app.js shows it.
import { meters } from "./walkroute.js";

export const MAX_WALK_M = 8000, THERE_M = 60;
const dist = (m) => (m < 1000 ? `${Math.round(m)} m` : `${(m / 1000).toFixed(1)} km`);
export const tooFar = (name, m) => `${name} is ${dist(m)} away, too far for a walking route. Beacon's routes are for walking.`;

// Her saved place as {name, at}, only when its exact address is known. A booking whose street wasn't found was put in
// the middle of its town: fine for checking hospitals, but a route must never lead there. null = ask for the address.
export function exactStay(saved) {
  if (!saved?.at || saved.sample || !(saved.exact ?? saved.typed)) return null;
  return { name: saved.booking?.hotel || "Where you're staying", at: saved.at };
}

// Around here a stop alerts nobody. Also a booking saved before Beacon kept "exact": it can't lead a route, but at her
// hotel it must not alert her people each time she sits still. Never one known to be only the middle of its town.
export function quietStay(saved) {
  return exactStay(saved)?.at || (saved?.at && !saved.sample && saved.exact === undefined ? saved.at : null);
}

// One tap on the house. -> {ask: true} (no exact address yet), {say: text}, or {go: place}.
export function houseTap(saved, at) {
  const stay = exactStay(saved);
  if (!stay) return { ask: true };
  if (!at) return { say: "Beacon doesn't know where you are yet. Allow location and try again." };
  const m = meters(at, stay.at);
  if (m < THERE_M) return { say: "You're already there." };
  if (m > MAX_WALK_M) return { say: tooFar(stay.name, m) };
  return { go: stay };
}
