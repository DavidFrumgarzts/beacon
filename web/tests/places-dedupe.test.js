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

// The places servers are asked all at once: a hanging server must not hold up one that answers.
import { overpass, OVERPASS } from "../live/js/places.js";
describe("overpass", () => {
  const ok = (data) => ({ ok: true, json: async () => data });
  const hang = (signal) => new Promise((_, no) => signal.addEventListener("abort", () => no(new Error("aborted"))));
  it("takes the first server that answers, without waiting for one that hangs", async () => {
    const started = Date.now();
    const data = await overpass("q", 5000, (url, { signal }) => (url === OVERPASS[1] ? Promise.resolve(ok({ elements: [{ id: 1 }] })) : hang(signal)));
    expect(data.elements).toHaveLength(1);
    expect(Date.now() - started).toBeLessThan(1000);
  });
  it("skips a busy server and one that ran out of time", async () => {
    const answers = [{ ok: false }, ok({ elements: [], remark: "runtime error: Query timed out" }), ok({ elements: [{ id: 7 }] })];
    const data = await overpass("q", 5000, (url) => Promise.resolve(answers[OVERPASS.indexOf(url)]));
    expect(data.elements[0].id).toBe(7);
  });
  it("answers null when no server answers", async () => {
    expect(await overpass("q", 50, (url, { signal }) => hang(signal))).toBeNull();
  });
  it("keeps a real empty answer (a place with nothing nearby)", async () => {
    expect((await overpass("q", 5000, () => Promise.resolve(ok({ elements: [] })))).elements).toEqual([]);
  });
});
