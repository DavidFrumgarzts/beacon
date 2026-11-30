// live/js/notify.js end to end, with a made-up server: an automatic alert never holds back an SOS, and an SOS is never
// called sent because another alert was. Nothing here reaches a real server.
import { beforeEach, expect, it, vi } from "vitest";

const saved = new Map();
vi.stubGlobal("localStorage", { getItem: (k) => saved.get(k) ?? null, setItem: (k, v) => saved.set(k, String(v)), removeItem: (k) => saved.delete(k) });
vi.stubGlobal("location", { search: "", origin: "http://localhost" });
vi.stubGlobal("navigator", { onLine: true });
vi.stubGlobal("addEventListener", () => {});
vi.mock("../live/js/answering.js", () => ({ paused: () => false }));
// The callable that notify.js loads from the SDK address: here it is globalThis.fakeServer.
vi.mock("../js/firebase.js", () => ({
  firebase: async () => ({ app: {} }), signedIn: async () => "uid",
  SDK: "data:text/javascript,export const getFunctions=()=>({});export const httpsCallable=()=>(x)=>globalThis.fakeServer(x);//",
}));
const { sendAlert, alertsSent, alertWaiting, flush } = await import("../live/js/notify.js");

let calls;
beforeEach(() => {
  saved.clear(); calls = [];
  saved.set("beacon.v1", JSON.stringify({ name: "Noa", contacts: [{ name: "Mom", phone: "+12025550101" }], trip: { tripId: "t", created: true } }));
});
const unavailable = () => Object.assign(new Error("down"), { code: "functions/unavailable" });

it("an automatic alert that never finishes doesn't hold back an SOS", async () => {
  let release;
  const stuck = new Promise((ok) => { release = ok; });
  globalThis.fakeServer = async ({ kind }) => { calls.push(kind); if (kind === "danger") await stuck; return { data: { sent: kind === "sos" ? 1 : 3 } }; };
  const danger = sendAlert("danger", { place: "A" });
  await vi.waitFor(() => expect(calls).toEqual(["danger"]));
  const still = sendAlert("still", { minutes: 5 });
  expect(await sendAlert("sos", { message: "Help" })).toEqual({ status: "sent", count: 1 }); // its own count
  expect(calls).toEqual(["danger", "sos"]); // sent while the danger alert is still stuck
  expect(JSON.parse(saved.get("beacon.alertQueue")).map((q) => q.kind)).toEqual(["danger", "still"]);
  release();
  expect(await danger).toEqual({ status: "sent", count: 3 });
  expect(await still).toEqual({ status: "sent", count: 3 });
  expect(calls).toEqual(["danger", "sos", "still"]); // each exactly once
  expect(alertsSent()).toHaveLength(3);
  expect(JSON.parse(saved.get("beacon.alertQueue"))).toEqual([]);
});
it("an SOS held with no connection goes once there is one", async () => {
  globalThis.fakeServer = async ({ kind }) => { calls.push(kind); return { data: { sent: 1 } }; };
  navigator.onLine = false;
  expect((await sendAlert("sos")).status).toBe("waiting");
  expect((await sendAlert("danger", { place: "A" })).status).toBe("waiting");
  navigator.onLine = true;
  await flush();
  expect(calls).toContain("sos");
  expect(alertsSent().find((a) => a.what === "SOS").count).toBe(1);
  await vi.waitFor(() => expect(alertsSent()).toHaveLength(2)); // the automatic one too
});
it("an SOS that reached nobody never borrows another alert's success", async () => {
  globalThis.fakeServer = async ({ kind }) => ({ data: { sent: kind === "sos" ? 0 : 2 } });
  const [sos] = await Promise.all([sendAlert("sos"), sendAlert("late", { place: "A" })]);
  expect(sos).toEqual({ status: "sent", count: 0 });
});
it("a failed SOS waits; a failed \"I'm OK\" is dropped and says so", async () => {
  globalThis.fakeServer = async () => { throw unavailable(); };
  expect((await sendAlert("sos")).status).toBe("waiting");
  expect(alertWaiting()).toBe("SOS");
  expect((await sendAlert("ok")).status).toBe("offline");
  expect(JSON.parse(saved.get("beacon.alertQueue")).map((q) => q.kind)).toEqual(["sos"]);
});
