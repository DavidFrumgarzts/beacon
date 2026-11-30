// When to ask again for a city's areas to avoid at night. The research itself runs on the server
// (backend/functions/areas.js has the rules: exact quotes from real sources, nothing about who lives there,
// no whole districts, only official sources alert anyone); live/js/areasearch.js asks and saves.
const DAY = 864e5;

// Every 14 days per city, online only; after a failed try, wait an hour.
export function needsAreaResearch(saved, now, online) {
  if (!online) return false;
  if (saved?.triedAt && now - saved.triedAt < 3600_000) return false;
  return !saved?.savedAt || now - saved.savedAt > 14 * DAY;
}

// "Show me the dangerous areas in Lisbon", "is Naples safe?", "where not to stay in Rome": the city she names, or
// null when the question isn't about another place's areas. Used before booking a hotel there.
const ABOUT_AREAS = /danger|unsafe|safe|avoid|red (zone|area)|sketchy|bad (area|neighbou?rhood|part)|\bareas?\b|neighbou?rhoods?|where (not )?to stay|hotel/i;
export function cityAsked(text) {
  const t = String(text || "").trim().replace(/[?.!]+$/, "").replace(/\s+(on|in) (the|a) map$/i, "").replace(/\s+(at night|tonight|now|please)$/i, "");
  if (!ABOUT_AREAS.test(t)) return null;
  const m = t.match(/^.*\b(?:in|of|for|around|near)\s+([\p{L}][\p{L}\s.'-]{1,40})$/u) || t.match(/^(?:is|are)\s+([\p{L}][\p{L}\s.'-]{1,40}?)\s+(?:safe|dangerous|unsafe)\b/iu);
  const name = m?.[1].trim().replace(/^(the city of|downtown|central)\s+/i, "");
  if (!name || ABOUT_AREAS.test(name) || /^(a|an|the|my|this|that|it|here|there|town|me|us|general|an? emergency)\b/i.test(name)) return null;
  return name;
}
