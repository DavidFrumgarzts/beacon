// The push alerts Beacon sends to family. The words are fixed here, on the server, so the function can't be
// used to send anything else: no links but Beacon's own map link, and short.
// Alerts per traveler per day, counted per phone. An SOS and "it's over" have their own limit, so automatic alerts
// can never use up the ones an SOS needs.
export const LIMIT_PER_DAY = 300, SOS_PER_DAY = 100;
const KINDS = ["sos", "danger", "still", "late", "ok", "ended"];

// saved: textLimits/{uid} ({day, count, sos}) or nothing. Returns what to save, or null when over that limit.
export function countAlert(saved, day, kind, phones) {
  const today = saved?.day === day ? saved : {};
  const next = { day, count: today.count || 0, sos: today.sos || 0 };
  const field = kind === "sos" || kind === "ended" ? "sos" : "count";
  next[field] += phones;
  return next[field] > (field === "sos" ? SOS_PER_DAY : LIMIT_PER_DAY) ? null : next;
}

const clean = (s, max) => String(s ?? "").replace(/https?:\/\/\S+|www\.\S+/gi, "").replace(/[\u0000-\u001f\u007f]+/g, " ").replace(/\s+/g, " ").trim().slice(0, max).trim();
const where = (lat, lng) => (Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180
  ? `https://maps.google.com/?q=${lat.toFixed(5)},${lng.toFixed(5)}` : "not known");
const digits = (s) => String(s ?? "").replace(/[^\d]/g, "").slice(0, 6);

// The push notification: {title, body} or {error: "kind" | "message"}.
export function buildPush(kind, d = {}) {
  const b = buildBody(kind, d);
  if (b.error) return b;
  const name = clean(d.name, 30) || "Your contact";
  const title = { sos: `SOS from ${name}`, danger: `${name} walked into an area marked dangerous`, still: `${name} hasn't moved for a while`, late: `${name} hasn't arrived in time`, ok: `${name} is OK`, ended: `${name}'s SOS is over` }[kind];
  return { title, body: b.body.replace(/^Beacon: /, "") };
}

function buildBody(kind, d) {
  if (!KINDS.includes(kind)) return { error: "kind" };
  const name = clean(d.name, 30) || "Your contact";
  const map = where(d.lat, d.lng), police = digits(d.police) || "112";
  const call = `Maybe call ${name}. Police there: ${police}.`;
  let body;
  if (kind === "sos") {
    // The apps' full message has its own location, map and family-link lines. Links are taken out and the map is
    // added below, so those lines would be left as bare labels.
    const msg = clean(String(d.message ?? "").replace(/^(Location|Map|Follow live): .*$/gim, ""), 480);
    if (!msg) return { error: "message" };
    body = `${msg} Where: ${map}`;
  } else if (kind === "danger") {
    body = `Beacon: ${name} just walked into an area marked dangerous (${clean(d.place, 60) || "on the map"}). Where: ${map} ${call}`;
  } else if (kind === "still") {
    const m = Math.min(Math.max(Math.round(Number(d.minutes) || 5), 5), 120);
    body = `Beacon: ${name} hasn't moved for ${m} minutes. Where: ${map} ${call}`;
  } else if (kind === "late") {
    body = `Beacon: ${name} hasn't finished the walk to ${clean(d.place, 60) || "the place on the map"} in time. Last seen: ${map} ${call}`;
  } else if (kind === "ok") {
    // She may keep her location out of "I'm OK": then there is no "Where".
    body = `${name} tapped "I'm OK".${map === "not known" ? "" : ` Where: ${map}`}`;
  } else {
    body = `${name} ended the SOS and says it's over.`;
  }
  return { body };
}
