// The saved streets in IndexedDB (localStorage is far too small): "areas" is the list, "ways" the streets of each.
// js/savedstreets.js decides what is saved and used. Nothing here ever throws or keeps Home waiting: with no storage
// (a private window, a full disk) there are simply no saved streets.
import { RADII, RETRY_MS, boxAround, needed, areasFor, afterSaving, slim, walkOn } from "../../js/savedstreets.js";

const WAIT_MS = 4000; // a storage that doesn't answer (some private windows) counts as empty
const soon = (work) => Promise.race([work, new Promise((_, no) => setTimeout(() => no(new Error("slow")), WAIT_MS))]);
const done = (req) => new Promise((ok, no) => { req.onsuccess = () => ok(req.result); req.onerror = () => no(req.error); });

let db = null;
function open() {
  db ??= new Promise((ok, no) => {
    const req = indexedDB.open("beacon-streets", 1);
    req.onupgradeneeded = () => { req.result.createObjectStore("areas", { keyPath: "id" }); req.result.createObjectStore("ways"); };
    req.onsuccess = () => { req.result.onversionchange = () => { req.result.close(); db = null; }; req.result.onclose = () => { db = null; }; ok(req.result); };
    req.onerror = () => no(req.error);
  }).catch((e) => { db = null; throw e; });
  return db;
}
const list = async () => done((await open()).transaction("areas").objectStore("areas").getAll());

// The list and the streets change in one transaction, so an area is never listed without its streets.
async function save(ways, box, keep) {
  const fresh = { id: crypto.randomUUID(), box, savedAt: Date.now() }, small = slim(ways);
  const { remove } = afterSaving(await list(), fresh, keep);
  const tx = (await open()).transaction(["areas", "ways"], "readwrite"), areas = tx.objectStore("areas"), store = tx.objectStore("ways");
  for (const id of remove) { areas.delete(id); store.delete(id); }
  areas.put(fresh); store.put(small, fresh.id);
  await new Promise((ok, no) => { tx.oncomplete = ok; tx.onabort = tx.onerror = () => no(tx.error); });
}

let saving = false, failedAt = -Infinity;
// Saves the streets around the first of these places that needs it (where she is, where she's staying). One download
// at a time; after a failed one it waits 3 minutes (the map servers are free and often busy).
// download(box) -> the ways, or null.
export async function keepStreets(places, download) {
  if (saving || !places.length || !navigator.onLine || Date.now() - failedAt < RETRY_MS) return;
  saving = true;
  try {
    const place = needed(places, await soon(list()), Date.now());
    if (!place) return;
    for (const radius of RADII) {
      const box = boxAround(place, radius), ways = await download(box);
      if (!ways?.length) continue;
      try { await save(ways, box, places); return; } catch { /* too big for this device: the smaller one */ }
    }
    failedAt = Date.now();
  } catch { failedAt = Date.now(); } finally { saving = false; }
}

// The walk on the saved streets ({safe, fastest}), or null when they don't cover it or don't connect it.
export async function savedWalk(a, b, avoid) {
  try {
    const use = areasFor(a, b, await soon(list()));
    if (!use) return null;
    const store = (await soon(open())).transaction("ways").objectStore("ways");
    const ways = (await soon(Promise.all(use.map((area) => done(store.get(area.id)))))).flatMap((x) => x || []);
    return walkOn(ways, a, b, avoid);
  } catch { return null; }
}
