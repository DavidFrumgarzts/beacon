import { describe, expect, it } from "vitest";
import { hasArrived, metresToEdge, navShot, navStatus, screenOnFor, spotOn } from "../js/navigate.js";

// A line 1000 m north, then 500 m east, at the equator so metres are easy.
const M = 1 / 111195, T = 1_800_000_000_000, MIN = 60000;
const path = [[0, 0], [1000 * M, 0], [1000 * M, 500 * M]];
const fix = (north, east = 0, accuracy = 10, time = T) => ({ at: [north * M, east * M], accuracy, time });

describe("where she is on the line", () => {
  it("is measured to the line, not its corners", () => {
    const s = spotOn(path, fix(400, 20).at);
    expect(s.left).toBeCloseTo(1100, 0); expect(s.off).toBeCloseTo(20, 0); expect(s.ahead).toBeCloseTo(0, 0);
    expect(spotOn(path, fix(1000, 100).at).ahead).toBeCloseTo(90, 0);
    expect(spotOn(path, fix(1000, 500).at).ahead).toBeNull();
  });
  it("there and back along the same street: never says too little is left", () => {
    expect(spotOn([[0, 0], [500 * M, 0], [0, 5 * M]], fix(100).at).left).toBeGreaterThan(890);
  });
  it("copes with an empty or one-point line", () => { expect(spotOn([], [0, 0])).toBeNull(); expect(spotOn([[0, 0]], [0, 0]).left).toBe(0); });
});

describe("what the walking map says", () => {
  const status = (f, more = {}) => navStatus({ fix: f, path, now: T, ...more });
  it("distance and minutes left, from a good new reading only", () => {
    expect(status(fix(500))).toEqual({ left: "1.0 km", minutes: "13 min" });
    expect(status(fix(1000, 496))).toEqual({ left: "10 m", minutes: "1 min" });
    expect(status(fix(500, 0, 90)).message).toMatch(/^Finding/);
    expect(status(fix(500, 0, null)).message).toMatch(/^Finding/);
    expect(status(null).message).toMatch(/^Finding/);
    expect(status(fix(500, 0, 10, T - 2 * MIN)).message).toBe("GPS lost. The map may be behind.");
    expect(status(fix(500), { denied: true }).message).toMatch(/^Location is off/);
  });
  it("off the line it claims no progress and never says which way to go", () => { expect(status(fix(500, 80))).toEqual({ message: "You're off the blue line." }); });
  it("arrives only within 60 m, on a good reading taken since she pressed Navigate", () => {
    const to = path[2];
    expect(hasArrived(fix(1000, 450), to, T)).toBe(true);
    expect(hasArrived(fix(1000, 430), to, T)).toBe(false);
    expect(hasArrived(fix(1000, 500, 61), to, T)).toBe(false);
    expect(hasArrived(fix(1000, 500, null), to, T)).toBe(false);
    expect(hasArrived(fix(1000, 500), to, T + 1)).toBe(false);
    expect(status(fix(0), { arrived: true }).message).toBe("You've arrived.");
  });
});

it("the distance to a red area is to its edge, not its corners", () => {
  const zone = { ring: [[0, -500 * M], [0, 500 * M], [100 * M, 500 * M], [100 * M, -500 * M]] };
  expect(metresToEdge([-60 * M, 0], zone)).toBeCloseTo(60, 0);
  expect(metresToEdge([50 * M, 0], zone)).toBe(0);
});

it("the screen stays on until she arrives, or 20 minutes past the planned time", () => {
  const n = { arrived: false, startedAt: T, minutes: 10 };
  expect(screenOnFor(n, T + 5 * MIN)).toBe(25 * MIN);
  expect(screenOnFor(n, T + 31 * MIN)).toBe(0);
  expect(screenOnFor({ ...n, arrived: true }, T)).toBe(0);
});

it("the map turns the way she faces, else the way the line goes, and looks from higher up off the line", () => {
  expect(navShot(path, fix(500).at, 123)).toEqual({ bearing: 123, out: 0 });
  expect(navShot(path, fix(500).at, null).bearing).toBeCloseTo(0, 0);
  expect(navShot(path, fix(500, 200).at, null).bearing).toBeNull();
  expect(navShot(path, fix(500, 200).at, null).out).toBeCloseTo(2, 3);
  expect(navShot(path, fix(500).at, 123, true).bearing).toBe(0);
});
