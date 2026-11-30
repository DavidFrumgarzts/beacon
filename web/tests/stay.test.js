import { describe, expect, it } from "vitest";
import { exactStay, houseTap, quietStay } from "../js/stay.js";

const at = [41.3083, -72.9279], far = (m) => [at[0] + m / 111195, at[1]];
const saved = (place, more = {}) => ({ booking: { hotel: "The Study" }, at: place, sample: false, ...more });

describe("where she's staying", () => {
  it("counts only with its exact address", () => {
    expect(exactStay(saved(at, { exact: true }))).toEqual({ name: "The Study", at });
    expect(exactStay(saved(at, { exact: false, typed: true }))).toBeNull(); // only its town was found
    expect(exactStay(saved(at, { typed: true }))).not.toBeNull(); // typed before Beacon kept "exact"
    expect(exactStay(saved(at))).toBeNull(); // an old booking: it may be the middle of the town
    expect(exactStay(saved(at, { exact: true, sample: true }))).toBeNull();
    expect(exactStay(null)).toBeNull();
  });
});

describe("where a stop alerts nobody", () => {
  it("is also a booking saved before Beacon kept \"exact\", but never a known town centre", () => {
    expect(quietStay(saved(at, { exact: true }))).toEqual(at);
    expect(quietStay(saved(at))).toEqual(at);
    expect(quietStay(saved(at, { exact: false }))).toBeNull();
    expect(quietStay(saved(at, { exact: false, typed: true }))).toBeNull();
    expect(quietStay(saved(at, { sample: true }))).toBeNull();
    expect(quietStay(null)).toBeNull();
  });
});

describe("the house on Home's bar", () => {
  it("asks for the address when there is no exact one, also with no position", () => {
    expect(houseTap(null, at)).toEqual({ ask: true });
    expect(houseTap(saved(at), null)).toEqual({ ask: true });
  });
  it("says why there is no route", () => {
    expect(houseTap(saved(at, { exact: true }), null).say).toMatch(/doesn't know where you are yet/);
    expect(houseTap(saved(far(40), { exact: true }), at).say).toBe("You're already there.");
    expect(houseTap(saved(far(12000), { exact: true }), at).say).toBe("The Study is 12.0 km away, too far for a walking route. Beacon's routes are for walking.");
  });
  it("otherwise goes there", () => {
    expect(houseTap(saved(far(900), { exact: true }), at).go).toEqual({ name: "The Study", at: far(900) });
  });
});
