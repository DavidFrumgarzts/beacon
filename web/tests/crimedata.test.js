import { describe, it, expect } from "vitest";
import { sourceFor, boxAround, nycUrls, parseNyc, ukUrls, lastMonths, parseUk, describe as describeSrc } from "../js/crimedata.js";

// Trimmed copies of real replies (fields as the APIs send them).
const NYC_ROWS = [
  { latitude: "40.756", longitude: "-73.9865", ofns_desc: "ROBBERY" },
  { latitude: "40.7561", longitude: "-73.9866", ofns_desc: "FELONY ASSAULT" },
  { latitude: "40.7562", longitude: "-73.9867", ofns_desc: "GRAND LARCENY" },
  { latitude: "0", longitude: "0", ofns_desc: "ROBBERY" }, // not geocoded
  { ofns_desc: "ROBBERY" },
];
const UK_ROWS = [
  { category: "robbery", location: { latitude: "51.503587", longitude: "-0.105417", street: { id: 1682040, name: "On or near The Cut" } }, month: "2026-09" },
  { category: "theft-from-the-person", location: { latitude: "51.5051", longitude: "-0.0889", street: { id: 1, name: "On or near Supermarket" } }, month: "2026-09" },
  { category: "violent-crime", location: { latitude: "51.5052", longitude: "-0.0890", street: { id: 2, name: "On or near Further/higher Educational Building" } }, month: "2026-09" },
  { category: "robbery", location: { latitude: "0", longitude: "0", street: { name: "" } } },
];

describe("which police data covers a place", () => {
  it("New York by position; the UK only when the phone says gb (the box also covers Ireland)", () => {
    expect(sourceFor([40.758, -73.9855])).toBe("nyc");
    expect(sourceFor([51.5079, -0.0877], "gb")).toBe("uk");
    expect(sourceFor([53.35, -6.26], "ie")).toBe(null);
    expect(sourceFor([26.92, 75.79], "in")).toBe(null); // Jaipur: no crime layer, nothing invented
    expect(sourceFor([-22.91, -43.18], "br")).toBe(null);
  });
});

describe("New York (NYPD complaints, SODA)", () => {
  it("asks both datasets for street crime at night, outdoors, in the box, since the date", () => {
    const urls = nycUrls(boxAround([40.76, -73.98], 3.5), new Date("2025-09-30T00:00:00Z"));
    expect(urls).toHaveLength(2);
    expect(urls[0]).toContain("/resource/5uac-w243.json");
    expect(urls[1]).toContain("/resource/qgea-i56i.json");
    const where = new URL(urls[0]).searchParams.get("$where");
    expect(where).toContain("'ROBBERY','FELONY ASSAULT'");
    expect(where).toContain("LARCENY,GRAND FROM PERSON");
    expect(where).toContain("loc_of_occur_desc!='INSIDE'");
    expect(where).toContain("cmplnt_fr_tm>='18:00:00' OR cmplnt_fr_tm<'06:00:00'");
    expect(where).toContain("cmplnt_fr_dt>='2025-09-30'");
    expect(where).not.toMatch(/RAPE|SEX/);
  });
  it("reads rows into points and drops the ones with no position", () => {
    expect(parseNyc(NYC_ROWS)).toEqual([
      { lat: 40.756, lng: -73.9865, kind: "robbery" },
      { lat: 40.7561, lng: -73.9866, kind: "assault" },
      { lat: 40.7562, lng: -73.9867, kind: "theft" },
    ]);
    expect(parseNyc({ error: true })).toEqual([]);
  });
});

describe("UK (data.police.uk)", () => {
  it("one URL per category and month, the last 3 months", () => {
    expect(lastMonths("2026-02", 3)).toEqual(["2026-02", "2026-01", "2025-12"]);
    const urls = ukUrls([51.5079, -0.0877], ["2026-09"]);
    expect(urls).toEqual([
      "https://data.police.uk/api/crimes-street/robbery?lat=51.50790&lng=-0.08770&date=2026-09",
      "https://data.police.uk/api/crimes-street/violent-crime?lat=51.50790&lng=-0.08770&date=2026-09",
      "https://data.police.uk/api/crimes-street/theft-from-the-person?lat=51.50790&lng=-0.08770&date=2026-09",
    ]);
  });
  it("keeps real street names, not the kind of place a point is snapped to", () => {
    expect(parseUk(UK_ROWS)).toEqual([
      { lat: 51.503587, lng: -0.105417, kind: "robbery", street: "The Cut" },
      { lat: 51.5051, lng: -0.0889, kind: "theft", street: "" },
      { lat: 51.5052, lng: -0.089, kind: "assault", street: "" },
    ]);
  });
  it("says where it comes from", () => {
    expect(describeSrc("nyc")).toMatchObject({ origin: "Police data", period: "last 12 months", night: true });
    expect(describeSrc("uk")).toMatchObject({ origin: "Police data", period: "last 3 months", night: false, licence: "Open Government Licence v3.0" });
  });
});

import { US_CITIES, cityUrl, cityLatestUrl, parseCity } from "../js/crimedata.js";
describe("Chicago, San Francisco and Seattle (each city's police feed)", () => {
  it("each city is found by position, and nowhere else gets a layer", () => {
    expect(sourceFor([41.8781, -87.6298], "us")).toBe("chicago");
    expect(sourceFor([37.7793, -122.4193], "us")).toBe("sf");
    expect(sourceFor([47.6062, -122.3321], "us")).toBe("seattle");
    expect(sourceFor([34.0522, -118.2437], "us")).toBe(null); // Los Angeles: its feed stopped in 2024
    expect(sourceFor([41.3083, -72.9279], "us")).toBe(null); // New Haven
  });
  it("asks for street crime at night, in the box, since the date", () => {
    const u = decodeURIComponent(cityUrl("chicago", [41.86, -87.66, 41.9, -87.61], new Date("2025-11-21T00:00:00Z")).replace(/\+/g, " "));
    expect(u).toContain("https://data.cityofchicago.org/resource/ijzp-q8t2.json?");
    expect(u).toContain("primary_type='ROBBERY'");
    expect(u).toContain("domestic=false");
    expect(u).toContain("date_extract_hh(date)>=18 OR date_extract_hh(date)<6");
    expect(u).toContain("latitude between 41.86 and 41.9 AND longitude between -87.66 and -87.61");
    expect(u).toContain("date>='2025-11-21'");
    expect(u).not.toMatch(/sex|rape/i);
  });
  it("Seattle keeps positions as text: compared as text, west and east swapped", () => {
    const u = decodeURIComponent(cityUrl("seattle", [47.59, -122.36, 47.63, -122.31], new Date("2025-11-28T00:00:00Z")).replace(/\+/g, " "));
    expect(u).toContain("latitude between '47.59' and '47.63' AND longitude between '-122.31' and '-122.36'");
  });
  it("asks each feed for its newest report date", () => {
    expect(decodeURIComponent(cityLatestUrl("sf")).replace(/\+/g, " ")).toBe("https://data.sf.gov/resource/wg3w-h783.json?$select=max(incident_datetime) as d");
  });
  it("reads rows into points and drops hidden positions", () => {
    expect(parseCity([{ lat: "41.88", lng: "-87.63", k: "ROBBERY" }, { lat: "47.6", lng: "-122.33", k: "Aggravated Assault" }, { lat: "37.78", lng: "-122.41", k: "Larceny Theft - Pickpocket" }, { lat: "REDACTED", lng: "REDACTED", k: "Robbery" }, { lat: "41.9", lng: "-87.6", k: "BATTERY" }]))
      .toEqual([{ lat: 41.88, lng: -87.63, kind: "robbery" }, { lat: 47.6, lng: -122.33, kind: "assault" }, { lat: 37.78, lng: -122.41, kind: "theft" }, { lat: 41.9, lng: -87.6, kind: "assault" }]);
    expect(parseCity({ error: true })).toEqual([]);
  });
  it("is described as police data from the last 12 months, at night, with the city's page", () => {
    expect(describeSrc("seattle")).toMatchObject({ origin: "Police data", period: "last 12 months", night: true, source: US_CITIES.seattle.page });
  });
});
