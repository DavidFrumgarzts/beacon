import { describe, expect, it } from "vitest";
import { endOf, routeSummary, routeWarnings, withEnds } from "../js/routecard.js";

const box = (lat, lng, d = 0.001) => [[lat - d, lng - d], [lat - d, lng + d], [lat + d, lng + d], [lat + d, lng - d]];
const from = [41.3, -72.93], to = { name: "Union Station", at: [41.31, -72.93] };
const way = (more = {}) => ({ to, route: { path: withEnds(from, [[41.301, -72.93], [41.309, -72.93]], to.at), metres: 1234, minutes: 15, dangerMetres: 0, ...more } });

describe("the short route card", () => {
  it("one line: distance and minutes", () => {
    expect(routeSummary(way().route)).toBe("1.2 km · 15 min");
    expect(routeSummary({ metres: 40, minutes: 0 })).toBe("40 m · 1 min");
  });
  it("no warnings when nothing known is on the route, and it never says it is safe", () => {
    expect(routeWarnings(way(), [{ name: "Elsewhere", ring: box(41.5, -72.5) }], [])).toEqual([]);
  });
  it("crosses a red area: how far when Beacon made the route", () => {
    expect(routeWarnings(way({ dangerMetres: 180 }), [{ ring: box(41.305, -72.93) }])).toEqual(["No way around it: 180 m through an area to avoid."]);
    expect(routeWarnings(way(), [{ ring: box(41.305, -72.93) }])).toEqual(["This route goes through an area to avoid."]);
  });
  it("the place itself, and the steps before the first street, count", () => {
    expect(routeWarnings(way(), [{ ring: box(41.31, -72.93, 0.0004) }])).toContain("Union Station itself is inside an area to avoid.");
    expect(routeWarnings(way(), [{ ring: box(41.3, -72.93, 0.0004) }])).toEqual(["This route goes through an area to avoid."]);
  });
  it("passes a zone from police data", () => {
    const zone = { name: "Around Chapel Street", rings: [box(41.305, -72.93)], origin: "Police data" };
    expect(routeWarnings(way(), [], [zone])).toEqual(["Passes a red zone from police data (Chapel Street)."]);
    expect(routeWarnings(way(), [], [{ ...zone, rings: [box(41.31, -72.93, 0.0004)] }])[0]).toBe("Union Station itself is inside an area to avoid.");
  });
  it("knows where the walk ends, so the zones there count however far away it is", () => {
    expect(endOf(way())).toEqual(to.at);
    expect(endOf({ route: way().route })).toEqual(to.at); // a way back: the end of its line
    expect(endOf({ ...way(), drive: { name: "Hospital" } })).toBeNull();
    expect(endOf({ partial: true })).toBeNull();
    expect(endOf(null)).toBeNull();
  });
  it("keeps the crossing warning for a way back with no named place", () => {
    expect(routeWarnings({ route: way({ dangerMetres: 50 }).route }, [])).toHaveLength(1);
    expect(routeWarnings({ route: way().route }, [{ ring: box(41.31, -72.93, 0.0004) }], [], "Home")).toContain("Home itself is inside an area to avoid.");
    expect(routeWarnings(null)).toEqual([]);
  });
});
