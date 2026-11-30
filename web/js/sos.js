// SOS: turns a few words into a clear message. It goes to her people as a push alert (live/js/notify.js).
// HYBRID AI: the model only rewrites her words into one or two clear sentences. Everything else in the
// message (coordinates, map link, family link, the police number) is added by code in js/messages.js.
import { askAi } from "./ai.js";
import { pack } from "./pack.js";
import { alertText, plainSentence } from "./messages.js";
import { clockText } from "./timeline.js";
import { sosSentencePrompt } from "./prompts.js";

// realFix: your real GPS position ({ lat, lng, takenAtMillis, accuracy }) or null. We never put the demo
// map's position in an SOS, because family would be sent to the wrong place.
// familyLink: the page family can follow (js/incident.js), or null.
// Returns { text, source }: source is "on_device" or "in_cloud" when AI rewrote her words, null for the plain sentence.
export async function writeSos(name, note, realFix, familyLink = null) {
  const profile = { name, pronoun: "UseName" };
  const ai = await askAi(sosSentencePrompt(profile, note), { feature: "sos" });
  const usable = ai && ai.text.length <= 400; // a rambling answer is not a rewrite: use her own words
  const fix = realFix ? { point: { lat: realFix.lat, lng: realFix.lng } } : null;
  const time = realFix?.takenAtMillis ? clockText(realFix.takenAtMillis) : null;
  return { text: alertText(profile, usable ? ai.text : plainSentence(profile, note), fix, time, pack.police, familyLink), source: usable ? ai.source : null };
}
