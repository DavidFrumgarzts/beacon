import { describe, it, expect } from "vitest";
import { STEPS, nextStep, skipTo } from "../js/onboarding.js";

describe("onboarding order", () => {
  it("starts with the picture intro, then asks for one thing per screen, ending on the city getting ready", () => {
    expect(STEPS).toEqual(["intro", "where", "people", "scan", "trip", "ready"]);
    expect(nextStep("intro", { contacts: 0 })).toBe("where");
    expect(nextStep("where", { contacts: 0 })).toBe("people");
    expect(nextStep("ready", { contacts: 1 })).toBeNull();
  });
  it("offers the booking check near the end, after the scam check and before the city gets ready", () => {
    expect(nextStep("scan", { contacts: 1 })).toBe("trip");
    expect(nextStep("trip", { contacts: 1 })).toBe("ready");
    expect(skipTo("trip")).toBe("ready");
  });
  it("can't go past the trusted-people step without at least one person", () => {
    expect(nextStep("people", { contacts: 0 })).toBe("people");
    expect(nextStep("people", { contacts: 1 })).toBe("scan");
  });
  it("Skip jumps to the trusted-people step, and after it to the next screen", () => {
    expect(skipTo("intro")).toBe("people");
    expect(skipTo("where")).toBe("people");
    expect(skipTo("scan")).toBe("trip");
  });
});
