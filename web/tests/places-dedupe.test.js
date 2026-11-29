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

import { nearestPerKind } from "../live/js/places.js";
describe("nearestPerKind: zoomed out, only the closest few of each kind", () => {
  it("keeps the n nearest of each kind to you", () => {
    const at = { lat: 26.92, lng: 75.82 };
    const list = [p("far H", "hospital", 26.99, 75.82), p("near H", "hospital", 26.921, 75.82), p("mid H", "hospital", 26.93, 75.82), p("P", "police", 26.95, 75.82)];
    expect(nearestPerKind(list, at, 2).map((x) => x.name).sort()).toEqual(["P", "mid H", "near H"]);
  });
  it("without a position keeps everything", () => {
    expect(nearestPerKind([p("A", "hospital", 1, 1)], null, 1)).toHaveLength(1);
  });
});

import { nearest } from "../live/js/places.js";
describe("nearest: only places near you", () => {
  const rio = { lat: -22.9105, lng: -43.1825 };
  const ashkelonHospital = p("Barzilai Medical Center", "hospital", 31.6630, 34.5570), rioPolice = p("5º DP", "police", -22.9120, -43.1830);
  it("never returns a place from the city she left", () => {
    expect(nearest([ashkelonHospital], rio)).toBe(null);
    expect(nearest([ashkelonHospital, rioPolice], rio).name).toBe("5º DP");
  });
});
