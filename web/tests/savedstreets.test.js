// Routes with no connection: around the red areas, and never a made-up route. The same cases as the iPhone's
// SavedStreetsTests (its files are IndexedDB here: live/js/streetstore.js).
import { describe, expect, it } from "vitest";
import { FRESH_MS, KEEP_AREAS, afterSaving, areasFor, boxAround, covers, needed, slim, walkOn } from "../js/savedstreets.js";

const lat = 41.3, lng = -72.93, step = 0.001; // about 111 m by 84 m
const at = (row, col) => [lat + row * step, lng + col * step];
const range = (from, to) => Array.from({ length: to - from }, (_, i) => from + i);
// A grid of streets: rows and columns from..<to.
function grid(from = 0, to = 11) {
  const way = (name, points) => ({ type: "way", tags: { highway: "residential", name, surface: "asphalt" }, geometry: points.map(([a, b]) => ({ lat: a, lon: b })) });
  return range(from, to).flatMap((i) => [way(`Row ${i}`, range(from, to).map((c) => at(i, c))), way(`Column ${i}`, range(from, to).map((r) => at(r, i)))]);
}
const area = (id, p, radius, savedAt = 0) => ({ id, box: boxAround(p, radius), savedAt });

describe("a walk on saved streets", () => {
  it("goes around the red area", () => {
    const straight = walkOn(slim(grid()), at(5, 1), at(5, 9), []);
    expect(straight.safe.dangerMetres).toBe(0);
    expect(straight.safe.steps.map((s) => s.name)).toEqual(["Row 5"]);
    const red = [[lat + 0.0045, lng + 0.0035], [lat + 0.0045, lng + 0.0065], [lat + 0.0055, lng + 0.0065], [lat + 0.0055, lng + 0.0035]];
    const around = walkOn(slim(grid()), at(5, 1), at(5, 9), [red]);
    expect(around.safe.dangerMetres).toBe(0);
    expect(around.safe.metres).toBeGreaterThan(straight.safe.metres);
    expect(around.fastest.dangerMetres).toBeGreaterThan(0);
  });
  it("is never made up: not across a gap, not to an unsaved end, not far from any street", () => {
    const all = [area("a", at(3, 3), 500), area("b", at(43, 43), 500)];
    expect(areasFor(at(2, 2), at(43, 43), all)).toHaveLength(2);
    expect(walkOn([...grid(0, 6), ...grid(40, 46)], at(2, 2), at(43, 43), [])).toBeNull();
    expect(areasFor(at(2, 2), at(20, 20), all)).toBeNull();
    expect(walkOn(grid(0, 6), at(2, 2), at(9, 9), [])).toBeNull();
    expect(walkOn([], at(2, 2), at(3, 3), [])).toBeNull();
  });
  it("crosses from one saved area into the next where they overlap", () => {
    expect(walkOn([...grid(0, 8), ...grid(6, 14)], at(2, 2), at(12, 12), []).safe.metres).toBeGreaterThan(1500);
  });
});

describe("what is saved", () => {
  const here = at(0, 0), home = [41.4, -72.93];
  it("around her and where she's staying, again before she leaves it or after a month", () => {
    const a = area("a", here, 2000);
    expect(needed([here, home], [], 1)).toBe(here);
    expect(needed([here, home], [a], 1)).toBe(home);
    expect(needed([here], [a], 1)).toBeNull();
    expect(needed([[here[0] + 0.016, here[1]]], [a], 1)).not.toBeNull(); // 1.8 km away: near the edge
    expect(needed([here], [a], FRESH_MS + 1)).not.toBeNull();
    expect(areasFor(here, at(1, 1), [a])).not.toBeNull(); // old streets still work
  });
  it("keeps six areas, never dropping where she's staying, and a new download replaces the old one", () => {
    const stay = [40, -72];
    let all = [];
    range(0, 9).forEach((i) => { const p = [40 + i, -72]; all = afterSaving(all, area(`n${i}`, p, 1000, i), [stay, p]).kept; });
    expect(all).toHaveLength(KEEP_AREAS);
    expect(all.some((a) => covers(a.box, stay))).toBe(true);
    const again = afterSaving(all, area("again", stay, 1000, 99), [stay]);
    expect(again.kept).toHaveLength(KEEP_AREAS);
    expect(again.remove).toEqual(["n0"]);
  });
  it("a smaller download never replaces a bigger one", () => {
    expect(afterSaving([area("big", here, 2000)], area("small", here, 1000, 5), [here]).remove).toEqual([]);
  });
  it("only the tags the router reads", () => { expect(slim(grid(0, 2))[0].tags).toEqual({ highway: "residential", name: "Row 0" }); });
});
