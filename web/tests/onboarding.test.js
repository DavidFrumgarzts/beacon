import { describe, it, expect } from "vitest";
import { STEPS, nextStep, skipTo } from "../js/onboarding.js";

describe("onboarding order", () => {
  it("follows the Figma story, ending on the city getting ready", () => {
    expect(STEPS).toEqual(["night", "location", "nosignal", "people", "danger", "sos", "late", "scan", "trip", "ready"]);
    expect(nextStep("night", { contacts: 0 })).toBe("location");
    expect(nextStep("ready", { contacts: 1 })).toBeNull();
  });
  it("offers the booking check near the end, after the scam check and before the city gets ready", () => {
    expect(nextStep("scan", { contacts: 1 })).toBe("trip");
    expect(nextStep("trip", { contacts: 1 })).toBe("ready");
    expect(skipTo("trip")).toBe("ready");
  });
  it("can't go past the trusted-people step without at least one person", () => {
    expect(nextStep("people", { contacts: 0 })).toBe("people");
    expect(nextStep("people", { contacts: 1 })).toBe("danger");
    expect(nextStep("sos", { contacts: 1 })).toBe("late");
  });
  it("Skip jumps to the trusted-people step, and after it to the next screen", () => {
    expect(skipTo("night")).toBe("people");
    expect(skipTo("location")).toBe("people");
    expect(skipTo("danger")).toBe("sos");
    expect(skipTo("late")).toBe("scan");
    expect(skipTo("scan")).toBe("trip");
  });
});
