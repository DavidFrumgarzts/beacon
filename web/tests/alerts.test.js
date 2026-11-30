import { describe, it, expect } from "vitest";
import { dangerAlerts, stoppedMinutes, shouldAlertStill, watchRoute, routeIsLate, POLICE_NAME } from "../js/alerts.js";

const ring = [[26.9262, 75.8118], [26.9262, 75.8142], [26.938, 75.817], [26.938, 75.814]];
const T = 1_800_000_000_000, MIN = 60000, at = [26.93, 75.814], out = [26.95, 75.85];
const area = (id, origin) => ({ id, name: id, ring, origin });

describe("walked into a red area", () => {
  it("every source alerts, and overlapping police zones count as one area", () => {
    const police = (id) => ({ id, name: id, rings: [ring], origin: "Police data" });
    const areas = [area("Team", "Beacon's list"), area("Mine", "Marked by you"), { ...area("Posts", "Reported online"), official: false }, police("p1"), police("p2")];
    expect(dangerAlerts(at, areas, new Set(), {}, T).alert).toEqual(["Team", "Mine", "Posts", POLICE_NAME]);
  });
  it("alerts each time she walks in, not while she stays or wobbles at the edge", () => {
    const last = {}, areas = [area("A", "Reported online")];
    const first = dangerAlerts(at, areas, new Set(), last, T);
    expect(first.alert).toEqual(["A"]);
    expect(dangerAlerts(at, areas, first.inside, last, T + 20 * MIN).alert).toEqual([]);
    expect(dangerAlerts(out, areas, first.inside, last, T + MIN).inside.size).toBe(0);
    expect(dangerAlerts(at, areas, new Set(), last, T + 2 * MIN).alert).toEqual([]);
    expect(dangerAlerts(at, areas, new Set(), last, T + 6 * MIN).alert).toEqual(["A"]);
  });
});

describe("hasn't moved", () => {
  const p = (min, dLat = 0) => ({ lat: 26.92 + dLat, lng: 75.79, t: T - min * MIN });
  it("counts the minutes she's stayed within 40 m", () => { expect(stoppedMinutes([p(20, 0.01), p(6), p(4), p(2), p(0)], T)).toBe(6); });
  it("0 when she's moving", () => { expect(stoppedMinutes([p(4, 0.002), p(2, 0.001), p(0)], T)).toBe(0); });
  it("0 when the last position is old (GPS stopped)", () => { expect(stoppedMinutes([p(20), p(15), p(10)], T)).toBe(0); });
  it("back at the same spot after hours isn't one long stop", () => { expect(stoppedMinutes([p(180), p(178), p(2), p(0)], T)).toBe(2); });
  it("alerts once per stop, anywhere but where she's staying", () => {
    expect(shouldAlertStill({ at, minutes: 5 })).toBe(true);
    expect(shouldAlertStill({ at, home: out, minutes: 5 })).toBe(true);
    expect(shouldAlertStill({ at, home: at, minutes: 60 })).toBe(false);
    expect(shouldAlertStill({ at, minutes: 4 })).toBe(false);
    expect(shouldAlertStill({ at, minutes: 9, alertedThisStop: true })).toBe(false);
  });
});

describe("late on a walk", () => {
  const from = [41.3083, -72.9279], mid = [41.3093, -72.9279], to = [41.3163, -72.9279], due = T + 15 * MIN;
  const route = () => watchRoute({ name: "Home", to, minutes: 10, from, now: T });
  it("only after she started walking, once, 5 minutes after the planned time", () => {
    const looking = route();
    expect(routeIsLate(looking, from, due + MIN)).toBe(false);
    const r = route();
    expect(routeIsLate(r, mid, due - 1)).toBe(false);
    expect(routeIsLate(r, null, due)).toBe(true); // also when the GPS is lost
    expect(routeIsLate(r, mid, due + MIN)).toBe(false);
  });
  it("a rough position can't say she arrived", () => {
    const r = route();
    routeIsLate(r, mid, T + MIN); routeIsLate(r, to, T + 9 * MIN, 101);
    expect(routeIsLate(r, mid, due + MIN, 10)).toBe(true);
    const there = route();
    routeIsLate(there, mid, T + MIN); routeIsLate(there, to, T + 9 * MIN, 100);
    expect(routeIsLate(there, mid, due + MIN)).toBe(false);
  });
  it("not when she arrived, and not with no route", () => {
    const r = route();
    routeIsLate(r, mid, T + MIN); routeIsLate(r, to, T + 9 * MIN);
    expect(routeIsLate(r, mid, due + MIN)).toBe(false);
    expect(routeIsLate(null, mid, due)).toBe(false);
  });
});

it("the team's list still needs David's review before it is shown or alerts", async () => {
  const { areasFor } = await import("../js/areas.js");
  const list = [{ id: "x", city: "Jaipur", name: "Unreviewed", ring, fromHour: 0, toHour: 24, reviewed: false }];
  expect(areasFor("Jaipur", null, [], list)).toEqual([]);
  expect(areasFor("Jaipur", null, [], [{ ...list[0], reviewed: true }])).toHaveLength(1);
});
