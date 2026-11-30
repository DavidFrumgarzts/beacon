import { describe, it, expect } from "vitest";
import { STEPS, nextStep, skipTo } from "../js/onboarding.js";

describe("onboarding order", () => {
  it("starts with the picture intro (which asks for location itself), then her people, where she stays, and the city getting ready", () => {
    expect(STEPS).toEqual(["intro", "people", "trip", "ready"]);
    expect(nextStep("intro", { contacts: 0 })).toBe("people");
    expect(nextStep("people", { contacts: 1 })).toBe("trip");
    expect(nextStep("trip", { contacts: 1 })).toBe("ready");
    expect(nextStep("ready", { contacts: 1 })).toBeNull();
  });
  it("has no scam-check step in onboarding (the camera is asked the first time she scans)", () => {
    expect(STEPS).not.toContain("scan");
  });
  it("can't go past the trusted-people step without at least one person", () => {
    expect(nextStep("people", { contacts: 0 })).toBe("people");
  });
  it("Skip jumps to the trusted-people step, and after it to the next screen", () => {
    expect(skipTo("intro")).toBe("people");
    expect(skipTo("trip")).toBe("ready");
  });
});
