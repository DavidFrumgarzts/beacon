import { test } from "node:test";
import assert from "node:assert/strict";
import { buildPush, countAlert, LIMIT_PER_DAY, SOS_PER_DAY } from "./texts.js";

const base = { name: "Julia", lat: 26.91234, lng: 75.78765 };
const MAP = "https://maps.google.com/?q=26.91234,75.78765";

test("SOS: her words and the map", () => {
  const r = buildPush("sos", { ...base, message: "Julia needs help in Jaipur: being followed. Call Julia now." });
  assert.equal(r.title, "SOS from Julia");
  assert.equal(r.body, `Julia needs help in Jaipur: being followed. Call Julia now. Where: ${MAP}`);
});

test("SOS: the app's own location, map and link lines don't leave bare labels", () => {
  const message = `Julia needs help.\nLocation: 26.9, 75.8 at 1:56 AM\nMap: ${MAP}\nFollow live: https://homeward-6999c.web.app/f/abc#k=x\nCall Julia now.`;
  assert.equal(buildPush("sos", { ...base, message }).body, `Julia needs help. Call Julia now. Where: ${MAP}`);
});

test("danger: names the area, gives the map and the police number", () => {
  const r = buildPush("danger", { ...base, place: "Nahargarh Fort road", police: "112" });
  assert.equal(r.title, "Julia walked into an area marked dangerous");
  assert.equal(r.body, `Julia just walked into an area marked dangerous (Nahargarh Fort road). Where: ${MAP} Maybe call Julia. Police there: 112.`);
});

test("still: hasn't moved for 5 minutes", () => {
  const r = buildPush("still", { ...base, minutes: 5, police: "112" });
  assert.equal(r.body, `Julia hasn't moved for 5 minutes. Where: ${MAP} Maybe call Julia. Police there: 112.`);
});

test("I'm OK: with the map only when she shares her location", () => {
  assert.deepEqual(buildPush("ok", base), { title: "Julia is OK", body: `Julia tapped "I'm OK". Where: ${MAP}` });
  assert.equal(buildPush("ok", { name: "Julia" }).body, 'Julia tapped "I\'m OK".');
});

test("ended: the SOS is over", () => {
  assert.deepEqual(buildPush("ended", { name: "Julia" }), { title: "Julia's SOS is over", body: "Julia ended the SOS and says it's over." });
});

test("refuses unknown kinds, invites, and an SOS with no message", () => {
  assert.equal(buildPush("spam", base).error, "kind");
  assert.equal(buildPush("invite", base).error, "kind");
  assert.equal(buildPush("sos", { ...base, message: "" }).error, "message");
});

test("strips links and cuts long text so it can't be used for spam", () => {
  const r = buildPush("sos", { ...base, message: "help http://spam.example go " + "a".repeat(900) });
  assert.doesNotMatch(r.body, /spam\.example/);
  assert.ok(r.body.length <= 600);
  const n = buildPush("danger", { ...base, name: "Eve https://x.example".padEnd(80, "e"), place: "P", police: "112abc" });
  assert.doesNotMatch(n.title + n.body, /x\.example/);
  assert.match(n.body, /Police there: 112\./);
});

test("no position: says so instead of a broken link", () => {
  assert.match(buildPush("still", { ...base, lat: null, lng: undefined, minutes: 5, police: "112" }).body, /Where: not known/);
});

test("late: hasn't finished the walk in time", () => {
  const r = buildPush("late", { ...base, place: "Navy Pier", police: "911" });
  assert.equal(r.title, "Julia hasn't arrived in time");
  assert.equal(r.body, `Julia hasn't finished the walk to Navy Pier in time. Last seen: ${MAP} Maybe call Julia. Police there: 911.`);
});

test("a daily limit per traveler, but automatic alerts can never block an SOS", () => {
  const full = { day: "d", count: LIMIT_PER_DAY, sos: 0 };
  for (const kind of ["danger", "still", "late", "ok"]) assert.equal(countAlert(full, "d", kind, 1), null);
  assert.deepEqual(countAlert(full, "d", "sos", 3), { day: "d", count: LIMIT_PER_DAY, sos: 3 });
  assert.ok(countAlert(full, "d", "ended", 3));
  assert.equal(countAlert({ day: "d", count: 0, sos: SOS_PER_DAY }, "d", "sos", 1), null);
  assert.deepEqual(countAlert(full, "next day", "danger", 2), { day: "next day", count: 2, sos: 0 });
  assert.deepEqual(countAlert({ day: "d", count: 40 }, "d", "sos", 1), { day: "d", count: 40, sos: 1 }); // saved before SOS had its own
});
