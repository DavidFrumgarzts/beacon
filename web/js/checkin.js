// What Beacon answers when a trusted person asks how she is. Pure wording; the facts come from her phone.
// facts: { name, near: "MI Road, Jaipur" | null, minutesAgo: number | null, walkedKm?: number,
//          plan?: { place, minutesLeft, home } | null, inDanger?: boolean }

const ago = (m) => (m <= 1 ? "just now" : m < 60 ? `${m} min ago` : `${Math.round(m / 60)} h ago`);

export function answerText(f) {
  if (!f.near || f.minutesAgo == null) return `Beacon doesn't know where ${f.name} is right now. Her phone has no recent location.`;
  const lines = [`${f.name} was near ${f.near} ${ago(f.minutesAgo)}.`];
  if (f.walkedKm) lines.push(`She walked ${f.walkedKm} km in the last hour.`);
  if (f.plan) lines.push(`She's on her way back from ${f.plan.place}, about ${f.plan.minutesLeft} min from ${f.plan.home}.`);
  lines.push(f.inDanger ? "In an area to avoid at night." : "Not in a dangerous area.");
  return lines.join(" ");
}

export function answerPrompt(f) {
  return `Write one short, calm message (max 40 words) for ${f.name}'s family about where she is. Use only the facts below; add nothing, no advice, no guesses. Copy places exactly.
FACTS
${answerText(f)}`;
}

const hhmm = (t) => new Date(t).toLocaleTimeString("en-GB", { hour: "2-digit", minute: "2-digit" });
export function waitingText(name, lastAnswerAt) {
  return `Waiting for ${name}'s phone · checking every minute${lastAnswerAt ? ` · last answer at ${hhmm(lastAnswerAt)}` : ""}`;
}

// Whether a question gets her location: at most once every 5 minutes per person, and never for a question
// older than an hour (it would be answered with today's position long after it was asked).
export function decide(q, { now, lastByViewer }) {
  if (now - (q.askedAtMillis || 0) > 3600_000) return "too-old";
  const last = lastByViewer[q.viewerUid];
  if (last && now - last < 5 * 60_000) return "too-often";
  return "answer";
}

// The update her phone saves (locked) every few minutes, for when nobody can reach her phone: the plain answer
// (no AI: it goes every few minutes and her location stays off the cloud), her last position, and the
// last hour of her trail as [lat, lng, time]. Positions rounded to about 1 m.
const r5 = (x) => Math.round(x * 1e5) / 1e5;
export function savedUpdate(facts, trailPoints, now) {
  const at = facts.at ? { lat: r5(facts.at.lat), lng: r5(facts.at.lng), t: facts.at.t } : null;
  const hour = trailPoints.filter((p) => now - p.t < 3600_000);
  // At most about 100 points (and always the last): a car makes a point every few seconds, and the locked
  // update must stay under the 20,000-character limit in firestore.rules.
  const step = Math.ceil(hour.length / 100);
  const trail = hour.filter((_, i) => i % step === 0 || i === hour.length - 1).map((p) => [r5(p.lat), r5(p.lng), p.t]);
  // No "just now" in the text: the page says when it's from (the time of her last position).
  const text = answerText({ ...facts, minutesAgo: facts.minutesAgo == null ? null : 0 }).replace(/ just now\./, ".");
  return { text, at, trail, savedAt: now };
}

// Save every 5 minutes, or 2 minutes after the last save when there's a new point on her trail.
export const shouldSave = ({ now, lastSavedAt, lastPointAt }) =>
  now - lastSavedAt >= 5 * 60_000 || (now - lastSavedAt >= 2 * 60_000 && lastPointAt != null && lastPointAt > lastSavedAt);
