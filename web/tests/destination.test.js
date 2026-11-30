import { describe, it, expect } from "vitest";
import { destinationFrom } from "../js/trip.js";

describe("destinationFrom: an address typed into Ask Beacon", () => {
  it("takes a street address", () => {
    expect(destinationFrom("233 S Wacker Dr")).toBe("233 S Wacker Dr");
    expect(destinationFrom("Rua Augusta 120")).toBe("Rua Augusta 120");
  });
  it("takes 'directions to' and 'take me to'", () => {
    expect(destinationFrom("Directions to Millennium Park")).toBe("Millennium Park");
    expect(destinationFrom("how do I get to the Art Institute?")).toBe("Art Institute");
    expect(destinationFrom("take me to Union Station")).toBe("Union Station");
  });
  it("leaves questions and the way back alone", () => {
    expect(destinationFrom("Where can I get help?")).toBeNull();
    expect(destinationFrom("Is 5th street safe")).toBeNull();
    expect(destinationFrom("way to my hotel")).toBeNull();
    expect(destinationFrom("I think I'm being followed")).toBeNull();
  });
});

describe("destinationFrom: more ways people ask for a route", () => {
  it("understands everyday wording", () => {
    expect(destinationFrom("how to get to Navy Pier")).toBe("Navy Pier");
    expect(destinationFrom("I want to go to Willis Tower")).toBe("Willis Tower");
    expect(destinationFrom("where is the Art Institute?")).toBe("Art Institute");
    expect(destinationFrom("walk me to Union Station")).toBe("Union Station");
  });
  it("still leaves help questions alone", () => {
    expect(destinationFrom("where is the nearest hospital")).toBeNull();
    expect(destinationFrom("show me the areas to avoid")).toBeNull();
  });
});
