import { describe, it, expect } from "vitest";
import { needsAreaResearch } from "../js/arearesearch.js";

// The research rules (quotes, identity words, shapes) are tested in backend/functions/areas.test.js.
describe("when to research again", () => {
  it("every 14 days per city, online only, and not again within an hour of a failed try", () => {
    const now = 1_800_000_000_000;
    expect(needsAreaResearch(null, now, true)).toBe(true);
    expect(needsAreaResearch(null, now, false)).toBe(false);
    expect(needsAreaResearch({ savedAt: now - 3 * 864e5 }, now, true)).toBe(false);
    expect(needsAreaResearch({ savedAt: now - 15 * 864e5 }, now, true)).toBe(true);
    expect(needsAreaResearch({ savedAt: 0, triedAt: now - 600000 }, now, true)).toBe(false);
  });
});

// Ask Beacon: which city a question about areas names, if any.
import { cityAsked } from "../js/arearesearch.js";
describe("cityAsked", () => {
  it("finds the city in questions about its areas", () => {
    expect(cityAsked("Show me the dangerous areas in Lisbon")).toBe("Lisbon");
    expect(cityAsked("show dangerous areas in new haven on the map")).toBe("new haven");
    expect(cityAsked("Is Naples safe?")).toBe("Naples");
    expect(cityAsked("where not to stay in Rio de Janeiro")).toBe("Rio de Janeiro");
    expect(cityAsked("Which neighbourhoods should I avoid in São Paulo at night?")).toBe("São Paulo");
    expect(cityAsked("looking for a safe hotel in Tel Aviv")).toBe("Tel Aviv");
  });
  it("is null when no other place is named", () => {
    for (const q of ["Which areas should I avoid?", "I'm in a dangerous area", "Is it safe to walk here at night?", "I think I'm being followed", "Where can I get help?",
      "Is a ticket seller in Battery Park legit?", "Way back to my hotel", "What's the emergency number?", "is this area safe", "I feel unsafe in the park"]) expect(cityAsked(q), q).toBeNull();
  });
});
