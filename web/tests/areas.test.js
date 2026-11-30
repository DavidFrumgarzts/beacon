import { describe, it, expect } from "vitest";
import { activeAt, areasFor, TEAM_AREAS } from "../js/areas.js";

const ring = [[26.9, 75.8], [26.9, 75.81], [26.91, 75.81], [26.91, 75.8]];
const list = [
  { id: "a", city: "Jaipur", name: "Checked area", ring, fromHour: 22, toHour: 5, why: "x", source: "https://example.org", reviewed: true },
  { id: "b", city: "Jaipur", name: "Not reviewed yet", ring, fromHour: 22, toHour: 5, why: "x", source: "https://example.org", reviewed: false },
  { id: "c", city: "Rio de Janeiro", name: "Other city", ring, fromHour: 0, toHour: 24, why: "x", source: "https://example.org", reviewed: true },
];

describe("dangerous areas", () => {
  it("knows when an area applies, including past midnight", () => {
    const night = { fromHour: 22, toHour: 5 };
    expect(activeAt(night, 23)).toBe(true);
    expect(activeAt(night, 4)).toBe(true);
    expect(activeAt(night, 12)).toBe(false);
    expect(activeAt({ fromHour: 0, toHour: 24 }, 12)).toBe(true);
  });

  it("returns only reviewed areas for the city, at the right hour", () => {
    expect(areasFor("Jaipur", 23, [], list).map((a) => a.name)).toEqual(["Checked area"]);
    expect(areasFor("Jaipur", 12, [], list)).toEqual([]);
    expect(areasFor("jaipur", 23, [], list)[0].origin).toBe("Beacon's list");
  });

  it("always includes the areas she marked herself", () => {
    const mine = [{ name: "Marked by you", ring }];
    const got = areasFor("Lisbon", 12, mine, list);
    expect(got).toHaveLength(1);
    expect(got[0].origin).toBe("Marked by you");
  });

  it("ships nothing that David hasn't reviewed", () => {
    for (const a of TEAM_AREAS) {
      expect(a.source).toMatch(/^https:\/\//);
      expect(a.ring.length).toBeGreaterThanOrEqual(3);
    }
    expect(areasFor("Jaipur", 23).every((a) => TEAM_AREAS.find((t) => t.name === a.name)?.reviewed)).toBe(true);
  });
});

describe("areas for routing a whole evening", () => {
  it("with no hour, returns every reviewed area of the city, whatever its hours", () => {
    expect(areasFor("Jaipur", null, [], list).map((a) => a.name)).toEqual(["Checked area"]);
  });
});

describe("researched areas (web search, with sources)", () => {
  const ring = [[26.92, 75.80], [26.92, 75.81], [26.93, 75.81], [26.93, 75.80]];
  const r = (over) => ({ name: "MI Road underpass", ring, why: "Phone snatching at night.", fromHour: 22, toHour: 5, official: true,
    sources: [{ url: "https://gov.example/a", site: "gov.example", type: "official" }, { url: "https://reddit.com/b", site: "reddit.com", type: "traveler" }], ...over });
  it("join the list at the hours they apply, labelled with where they come from", () => {
    const got = areasFor("Jaipur", 23, [], [], [r()]);
    expect(got).toHaveLength(1);
    expect(got[0]).toMatchObject({ name: "MI Road underpass", origin: "Reported online", official: true });
    expect(got[0].sources).toHaveLength(2);
    expect(areasFor("Jaipur", 12, [], [], [r()])).toEqual([]);
    expect(areasFor("Jaipur", null, [], [], [r()])).toHaveLength(1); // routes: all night
  });
});

// Ask Beacon's list of areas: inside first, then nearest; names only when the position isn't known.
import { areaLines } from "../js/areas.js";
describe("areaLines", () => {
  const sq = (lat, lng, d = 0.001) => [[lat, lng], [lat, lng + d], [lat + d, lng + d], [lat + d, lng]];
  const areas = [{ name: "Far Park", ring: sq(41.9, -87.6) }, { name: "Near Square", ring: sq(41.881, -87.63) }, { name: "Here Street", ring: sq(41.8776, -87.6303) }];
  it("puts the area she is inside first, then the nearest", () => {
    const lines = areaLines(areas, [41.8781, -87.6298]);
    expect(lines[0]).toBe("Here Street: you are inside it now");
    expect(lines[1]).toMatch(/^Near Square: \d+ m away$/);
    expect(lines[2]).toMatch(/^Far Park: \d\.\d km away$/);
  });
  it("gives names only without a position, and at most max lines", () => {
    expect(areaLines(areas, null, 2)).toEqual(["Far Park", "Near Square"]);
  });
  it("is empty for a city with no areas", () => { expect(areaLines([], [1, 1])).toEqual([]); });
});
