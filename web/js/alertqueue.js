// The order alerts wait in, and what happened to one of them. Pure logic; live/js/notify.js sends them.
export const AUTOMATIC = ["danger", "still", "late"];

// The next alert to try, each once per pass. What she sent herself (SOS, "I'm OK", "ended") goes before any automatic
// alert, so those never hold back an SOS. Hers keep their order: an older "I'm OK" must not arrive after a newer SOS.
export function nextAlert(queue, tried) {
  const left = queue.filter((q) => !tried.has(q.id));
  return left.find((q) => !AUTOMATIC.includes(q.kind)) || left[0] || null;
}

// Tries everything waiting. Reads the queue again after each one, so an SOS added meanwhile goes next, not a minute later.
export async function drain(readQueue, attempt) {
  const tried = new Set();
  for (let item = nextAlert(readQueue(), tried); item; item = nextAlert(readQueue(), tried)) { tried.add(item.id); await attempt(item); }
}

// How many phones got this very alert. Another alert's number must never look like its success.
export const countFor = (log, id) => log.find((l) => l.id === id)?.count || 0;
