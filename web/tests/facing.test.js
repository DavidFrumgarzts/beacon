import { describe, it, expect } from "vitest";
import { backHeading, facingFrom } from "../js/facing.js";

describe("facing", () => {
  it("held upright, uses where the back points", () => {
    expect(backHeading(0, 90, 0)).toBeCloseTo(0, 5);    // facing north
    expect(backHeading(270, 90, 0)).toBeCloseTo(90, 5); // alpha 270 = turned clockwise 90: facing east
  });
  it("flat on an iPhone uses the compass and learns its offset; upright then uses the back", () => {
    const s = {};
    expect(facingFrom({ webkitCompassHeading: 90, alpha: 30, beta: 5, gamma: 0 }, s)).toBe(90);
    // Lift it upright without turning: alpha is unchanged, so she still faces east.
    expect(facingFrom({ webkitCompassHeading: 270, alpha: 30, beta: 90, gamma: 0 }, s)).toBeCloseTo(90, 5);
  });
  it("Android absolute alpha", () => {
    expect(facingFrom({ absolute: true, alpha: 270, beta: 0, gamma: 0 }, {})).toBe(90);
    expect(facingFrom({ absolute: true, alpha: 270, beta: 90, gamma: 0 }, {})).toBeCloseTo(90, 5);
  });
});
