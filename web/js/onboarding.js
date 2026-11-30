// The order of the first-launch screens, as pure logic. Screens are drawn in live/js/onboard.js.
// "intro" is four screens she swipes through (live/js/intro.js; Figma "Beacon onboarding (new look)"): what Beacon
// does, in pictures. A screen asks for what it needs right there: the first for her location, the last leads into
// adding her people. Then the camera and her hotel. SOS needs at least one trusted person, so nothing (not even
// Skip) goes past "people" without one.
export const STEPS = ["intro", "people", "scan", "trip", "ready"];

export function nextStep(step, { contacts }) {
  if (step === "people" && !contacts) return "people";
  const i = STEPS.indexOf(step);
  return i < 0 || i === STEPS.length - 1 ? null : STEPS[i + 1];
}

export function skipTo(step) {
  const i = STEPS.indexOf(step), people = STEPS.indexOf("people");
  return i < people ? "people" : STEPS[Math.min(i + 1, STEPS.length - 1)];
}
