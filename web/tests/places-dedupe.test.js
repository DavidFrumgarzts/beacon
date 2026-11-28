import { describe, it, expect } from "vitest";
import { oneEach } from "../live/js/places.js";

const p = (name, kind, lat, lng) => ({ name, kind, lat, lng, open24h: true });

describe("oneEach: one pin per real place", () => {
  it("drops a second place of the same kind within 150 m (OpenStreetMap often has a station twice)", () => {
    const out = oneEach([p("Police Thana Manak Chowk", "police", 26.9231805, 75.8275598), p("policr thana manak chowk", "police", 26.9224223, 75.8271042)]);
    expect(out.map((x) => x.name)).toEqual(["Police Thana Manak Chowk"]);
  });
  it("keeps different kinds at the same spot, and the same kind further apart", () => {
    const out = oneEach([p("A", "police", 26.92, 75.82), p("B", "hospital", 26.92, 75.82), p("C", "police", 26.93, 75.82)]);
    expect(out.map((x) => x.name)).toEqual(["A", "B", "C"]);
  });
});
