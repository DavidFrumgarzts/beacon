import { test, expect } from "vitest";
import { makeLinkKey, lockWith, openWith, linkKeyFrom } from "../js/seal.js";
import { familyLink } from "../js/incident.js";

test("a link key is 32 random bytes, written so it fits in a link", () => {
  const k = makeLinkKey();
  expect(k).toMatch(/^[A-Za-z0-9_-]{43}$/);
  expect(makeLinkKey()).not.toBe(k);
});

test("an update locked with the link key opens only with that key", async () => {
  const k = makeLinkKey(), lock = await lockWith(k, "Julia was near Av. Mem de Sá just now.");
  expect(Object.keys(lock).sort()).toEqual(["data", "iv"]);
  expect(lock.data).not.toContain("Julia");
  expect(await openWith(k, lock)).toBe("Julia was near Av. Mem de Sá just now.");
  await expect(openWith(makeLinkKey(), lock)).rejects.toThrow();
  await expect(openWith("not-a-key", lock)).rejects.toThrow();
});

test("the key is read from the part of the link after #", () => {
  expect(linkKeyFrom("#k=abc_DEF-123")).toBe("abc_DEF-123");
  expect(linkKeyFrom("")).toBeNull();
  expect(linkKeyFrom("#other=1")).toBeNull();
});

test("the family link carries the key after #, which browsers never send to a server", () => {
  const at = { hostname: "homeward-6999c.web.app", origin: "https://homeward-6999c.web.app" };
  expect(familyLink("ab".repeat(16), at, "KEY")).toBe(`https://homeward-6999c.web.app/f/${"ab".repeat(16)}#k=KEY`);
  expect(familyLink("ab".repeat(16), at)).toBe(`https://homeward-6999c.web.app/f/${"ab".repeat(16)}`);
});
