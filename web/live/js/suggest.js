// Places and addresses that match what she is typing, like a maps search (Photon: OpenStreetMap data, free, made for
// search-as-you-type; never Nominatim, whose rules forbid it). Used by Home's search and by "Where are you staying?".
import { meters } from "./places.js";

export const PAUSE_MS = 280; // waits for a pause in typing before it asks

// near: {lat, lng} or null. within: only places this close to her (metres). -> [{name, where, at, meters}] (nearest
// first when `within` is set, else the best match first); [] offline.
export async function suggest(text, near, { within = null, max = 5 } = {}) {
  if (!navigator.onLine || (within && !near)) return [];
  try {
    const url = `https://photon.komoot.io/api/?q=${encodeURIComponent(text)}${near ? `&lat=${near.lat}&lon=${near.lng}` : ""}&limit=8&lang=en`;
    const found = (await (await fetch(url, { signal: AbortSignal.timeout(6000) })).json()).features || [];
    const list = found.map((f) => {
      const q = f.properties, [lng, lat] = f.geometry.coordinates, street = [q.housenumber, q.street].filter(Boolean).join(" ");
      return { name: q.name || street, where: [q.name ? street : "", q.city || q.county, within ? "" : q.country].filter(Boolean).join(", "),
        at: [lat, lng], meters: near ? Math.round(meters(near, { lat, lng })) : null, countryCode: (q.countrycode || "").toLowerCase(),
        exact: q.type ? ["house", "street"].includes(q.type) : true };
    }).filter((x) => x.name);
    return (within ? list.filter((x) => x.meters < within).sort((x, y) => x.meters - y.meters) : list).slice(0, max);
  } catch { return []; }
}

// Suggestions under an address field. box: where they go; near: () => {lat, lng} | null; onPick(place) when she taps one.
export function suggestUnder(input, box, near, onPick) {
  let typed = 0;
  input.addEventListener("input", () => {
    const mine = ++typed, text = input.value.trim();
    box.replaceChildren();
    if (text.length < 3) return;
    setTimeout(async () => {
      if (mine !== typed) return;
      const found = (await suggest(text, near(), { max: 4 })).filter((x) => x.exact); // a whole town is not an address
      if (mine !== typed || !box.isConnected) return; // she typed on: an old answer must not replace a newer one
      box.replaceChildren(...found.map((x) => {
        const b = Object.assign(document.createElement("button"), { type: "button", className: "sugg" });
        const grow = Object.assign(document.createElement("span"), { className: "grow" });
        grow.append(Object.assign(document.createElement("span"), { className: "label", textContent: x.name }), Object.assign(document.createElement("span"), { className: "small", textContent: x.where }));
        b.append(Object.assign(document.createElement("i"), { className: "pin" }), grow);
        b.onclick = () => { typed++; onPick(x); };
        return b;
      }));
    }, PAUSE_MS);
  });
}
