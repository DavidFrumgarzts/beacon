// js/ai.js: every feature has a mode chosen on purpose, private features never reach the cloud,
// and the badge says only what Firebase AI Logic reported (response.inferenceSource).
import { afterEach, describe, expect, test } from "vitest";
import { FEATURES, PREFER_ON_DEVICE, ONLY_ON_DEVICE, ONLY_IN_CLOUD, modeFor, sourceOf, sourceLabel, askAi, testWith } from "../js/ai.js";

// A stand-in for the SDK's hybrid model: records the mode it was made with and answers from `source`.
function fakeSdk({ source = "in_cloud", text = "ok", deviceReady = false, online = true } = {}) {
  const made = [];
  testWith({
    deviceModelReady: async () => deviceReady,
    online: () => online,
    hybridModel: async (mode, schema) => { made.push({ mode, schema }); return { generateContent: async (parts) => { made.at(-1).parts = parts; return { response: { text: () => text, inferenceSource: source } }; } }; },
  });
  return made;
}
afterEach(() => testWith({ hybridModel: async () => null, deviceModelReady: async () => false, online: () => true }));

describe("the mode map", () => {
  test("each feature has one of the three modes, a name and a reason", () => {
    for (const f of Object.values(FEATURES)) {
      expect([PREFER_ON_DEVICE, ONLY_ON_DEVICE, ONLY_IN_CLOUD]).toContain(f.mode);
      expect(f.name).toBeTruthy(); expect(f.why).toBeTruthy();
    }
  });
  test("everyday answers prefer the device", () => {
    for (const f of ["ask", "sos", "scan", "bookingSample"]) expect(modeFor(f)).toBe(PREFER_ON_DEVICE);
  });
  test("private things are on the device only", () => {
    for (const f of ["checkin", "booking", "summary"]) expect(modeFor(f)).toBe(ONLY_ON_DEVICE);
  });
  test("city research is cloud only", () => expect(modeFor("cityScams")).toBe(ONLY_IN_CLOUD));
  test("a feature nobody listed gets the safe side", () => expect(modeFor("new-thing")).toBe(ONLY_ON_DEVICE));
});

describe("where an answer ran", () => {
  test("is read from the SDK's inferenceSource", () => {
    expect(sourceOf({ inferenceSource: "on_device" })).toBe("on_device");
    expect(sourceOf({ inferenceSource: "in_cloud" })).toBe("in_cloud");
  });
  test("is never guessed when the SDK doesn't say", () => {
    expect(sourceOf({})).toBe(null);
    expect(sourceOf({ inferenceSource: "somewhere" })).toBe(null);
    expect(sourceLabel(null)).toBe("");
  });
  test("the badge words", () => {
    expect(sourceLabel("on_device")).toBe("On this computer");
    expect(sourceLabel("in_cloud")).toBe("Cloud");
  });
});

describe("askAi", () => {
  test("asks the hybrid model with the feature's mode and passes the SDK's source on", async () => {
    const made = fakeSdk({ source: "on_device", text: " Walk to the pharmacy. " });
    expect(await askAi("where?", { feature: "ask" })).toEqual({ text: "Walk to the pharmacy.", source: "on_device", mode: PREFER_ON_DEVICE, feature: "ask" });
    expect(made).toEqual([{ mode: PREFER_ON_DEVICE, schema: undefined, parts: "where?" }]);
  });
  test("a private feature without Chrome's model makes no model call at all", async () => {
    const made = fakeSdk({ deviceReady: false });
    expect(await askAi("her location", { feature: "checkin" })).toBe(null);
    expect(made).toEqual([]);
  });
  test("a private feature with Chrome's model asks in ONLY_ON_DEVICE mode", async () => {
    const made = fakeSdk({ deviceReady: true, source: "on_device" });
    expect((await askAi("email text", { feature: "booking" })).source).toBe("on_device");
    expect(made[0].mode).toBe(ONLY_ON_DEVICE);
  });
  test("cloud-only research doesn't try with no connection", async () => {
    const made = fakeSdk({ online: false });
    expect(await askAi("scams in Rio", { feature: "cityScams" })).toBe(null);
    expect(made).toEqual([]);
  });
  test("a photo goes in the same request as the prompt", async () => {
    const made = fakeSdk();
    await askAi("what is this?", { feature: "scan", image: { data: "AAAA", mimeType: "image/jpeg" } });
    expect(made[0].parts).toEqual(["what is this?", { inlineData: { data: "AAAA", mimeType: "image/jpeg" } }]);
  });
  test("a JSON schema reaches the model", async () => {
    const schema = { type: "object", properties: { hotel: { type: "string" } } };
    const made = fakeSdk({ text: '{"hotel":"Ibis"}' });
    await askAi("read this", { feature: "bookingSample", schema });
    expect(made[0].schema).toEqual(schema);
  });
  test("no model, an empty answer or an error: null, so the caller uses its plain rules", async () => {
    testWith({ hybridModel: async () => null });
    expect(await askAi("q", { feature: "ask" })).toBe(null);
    fakeSdk({ text: "  " });
    expect(await askAi("q", { feature: "ask" })).toBe(null);
    testWith({ hybridModel: async () => ({ generateContent: async () => { throw new Error("offline"); } }) });
    expect(await askAi("q", { feature: "ask" })).toBe(null);
  });
});
