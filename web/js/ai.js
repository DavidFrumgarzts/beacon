// The one place Beacon web talks to AI: Firebase AI Logic's hybrid inference, and nothing else.
// Every model is made with getGenerativeModel(ai, { mode, inCloudParams, onDeviceParams }): the SDK decides
// between Chrome's built-in model (Gemini Nano, on this computer, works offline) and Gemini in the cloud,
// and says where each answer ran (response.inferenceSource). Beacon never guesses that.
//
// Each feature picks its mode on purpose (FEATURES below is the whole map):
//   PREFER_ON_DEVICE  everyday answers: on this computer when Chrome has its model, the cloud otherwise;
//   ONLY_ON_DEVICE    private things (her location, real booking emails): never sent to a cloud model;
//   ONLY_IN_CLOUD     what needs a big model's knowledge; done once online and saved for offline.
//
// The cloud side is the Gemini Developer API's free tier, in a Firebase project of its own that has no
// billing account (../ai-config.js), so it can never cost money. The free tier may use prompts to improve
// Google's products: one more reason private features are ONLY_ON_DEVICE.
// When no model answers, askAi returns null and every caller uses its plain rules.
import { SDK, usingEmulators } from "./firebase.js";

export const PREFER_ON_DEVICE = "prefer_on_device", ONLY_ON_DEVICE = "only_on_device", ONLY_IN_CLOUD = "only_in_cloud";

// The mode map. name and why are shown on the "AI in Beacon" screen and in the README.
export const FEATURES = {
  ask: { name: "Ask Beacon", mode: PREFER_ON_DEVICE, why: "Must work with no signal. The cloud helps when this device has no model." },
  sos: { name: "SOS message", mode: PREFER_ON_DEVICE, why: "Seconds matter and the signal may be gone." },
  scan: { name: "Scam photo check", mode: PREFER_ON_DEVICE, why: "Works at the ATM with no data. The photo stays on the device when it can." },
  checkin: { name: "Check-in answer", mode: ONLY_ON_DEVICE, why: "Her location never goes to a cloud model." },
  booking: { name: "Booking reader", mode: ONLY_ON_DEVICE, why: "Your emails stay on this device." },
  bookingSample: { name: "Booking reader (sample)", mode: PREFER_ON_DEVICE, why: "The sample is made-up text, so the cloud may help." },
  summary: { name: "Family summary", mode: ONLY_ON_DEVICE, why: "Her location and updates stay on the family's computer." },
  cityScams: { name: "Scams in a city", mode: ONLY_IN_CLOUD, why: "Needs a big model's knowledge. Done once online, saved for offline." },
};
export const modeFor = (feature) => FEATURES[feature]?.mode ?? ONLY_ON_DEVICE; // unknown feature: the safe side

// Where the SDK says this answer ran: "on_device", "in_cloud", or null when it didn't say (then no badge).
export function sourceOf(response) {
  const s = response?.inferenceSource;
  return s === "on_device" || s === "in_cloud" ? s : null;
}
// The words on the badge. "" = no badge (plain rules answered, or the SDK didn't say).
export function sourceLabel(source) {
  return source === "on_device" ? "On this computer" : source === "in_cloud" ? "Cloud" : "";
}

const CLOUD_MODEL = "gemini-3.5-flash-lite"; // the default; Remote Config's "cloud_model" can change it without a release

// ---------- Firebase AI Logic ----------
async function start() {
  if (usingEmulators) return null; // browser tests run with AI off
  try {
    const { aiConfig } = await import("../ai-config.js");
    if (!aiConfig?.apiKey || !aiConfig.appId) return null;
    const [{ initializeApp }, sdk] = await Promise.all([import(`${SDK}/firebase-app.js`), import(`${SDK}/firebase-ai.js`)]);
    const app = initializeApp(aiConfig, "beacon-ai");
    await appCheck(app, aiConfig);
    return { sdk, ai: sdk.getAI(app, { backend: new sdk.GoogleAIBackend() }), model: await cloudModelName(app) };
  } catch { return null; }
}
// App Check for the AI project (Firebase AI Logic enforces it). On the site: reCAPTCHA Enterprise, with the
// public site key in ai-config.js. On localhost: the debug token in firebase-config.js (a local file that is
// never uploaded), registered in both Firebase projects because the SDK keeps one debug token per page.
async function appCheck(app, config) {
  const local = ["localhost", "127.0.0.1", "[::1]"].includes(location.hostname);
  const key = local ? await import("../firebase-config.js").then((m) => m.firebaseConfig?.appCheckDebugToken, () => "") : config.recaptchaSiteKey;
  if (!key) return;
  try {
    const { initializeAppCheck, ReCaptchaEnterpriseProvider, CustomProvider } = await import(`${SDK}/firebase-app-check.js`);
    if (local) self.FIREBASE_APPCHECK_DEBUG_TOKEN = key;
    initializeAppCheck(app, { provider: local ? new CustomProvider({ getToken: () => Promise.reject(new Error("debug token only")) }) : new ReCaptchaEnterpriseProvider(key), isTokenAutoRefreshEnabled: true });
  } catch { /* the cloud then refuses, and the plain rules answer */ }
}
// The cloud model's name: the value Remote Config saved on an earlier visit, else the default. The fetch for
// next time runs in the background, so no answer waits for it.
async function cloudModelName(app) {
  try {
    const rc = await import(`${SDK}/firebase-remote-config.js`);
    const config = rc.getRemoteConfig(app);
    config.defaultConfig = { cloud_model: CLOUD_MODEL };
    await rc.activate(config);
    if (navigator.onLine) rc.fetchConfig(config).catch(() => {});
    return rc.getString(config, "cloud_model") || CLOUD_MODEL;
  } catch { return CLOUD_MODEL; }
}

// What the SDK asks Chrome's model for: text and pictures in, text out.
const DEVICE_OPTIONS = { expectedInputs: [{ type: "text", languages: ["en"] }, { type: "image" }], expectedOutputs: [{ type: "text", languages: ["en"] }] };
let started = null;
const models = new Map();
// One hybrid model per mode (and per JSON schema, for structured output).
async function hybridModel(mode, schema) {
  const fb = await (started ??= start());
  if (!fb) return null;
  const key = mode + (schema ? JSON.stringify(schema) : "");
  if (!models.has(key)) {
    models.set(key, fb.sdk.getGenerativeModel(fb.ai, {
      mode,
      inCloudParams: { model: fb.model, ...(schema ? { generationConfig: { responseMimeType: "application/json", responseJsonSchema: schema } } : {}) },
      ...(schema ? { onDeviceParams: { promptOptions: { responseConstraint: schema } } } : {}),
    }));
  }
  return models.get(key);
}
// ONLY_ON_DEVICE would wait for Chrome's model to download; Beacon answers with its plain rules instead until it's there.
async function deviceModelReady() {
  return (await deviceModelState()) === "available";
}
const env = { hybridModel, deviceModelReady, online: () => globalThis.navigator?.onLine !== false };
export function testWith(fakes) { Object.assign(env, fakes); } // unit tests only

// True when AI is set up on this page.
export async function aiReady() {
  return !!(await env.hybridModel(PREFER_ON_DEVICE));
}

// Asks the hybrid model. { feature } picks the mode from FEATURES; { schema } asks for JSON in that shape
// (on the device and in the cloud); { image: { data (base64), mimeType } } sends a photo with the prompt.
// Returns { text, source, mode, feature }, or null when no model could answer (the caller then uses its
// plain rules). source is where the SDK says it ran: "on_device", "in_cloud" or null.
export async function askAi(prompt, { feature, schema, image } = {}) {
  const mode = modeFor(feature);
  try {
    if (mode === ONLY_ON_DEVICE && !(await env.deviceModelReady())) return null;
    if (mode === ONLY_IN_CLOUD && !env.online()) return null;
    const model = await env.hybridModel(mode, schema);
    if (!model) return null;
    const parts = image ? [prompt, { inlineData: image }] : prompt;
    const result = await Promise.race([model.generateContent(parts), new Promise((_, no) => setTimeout(() => no(new Error("slow")), 60000))]);
    const text = result.response.text().trim();
    if (!text) return null;
    const answer = { text, source: sourceOf(result.response), mode, feature };
    remember(answer);
    return answer;
  } catch { return null; }
}

// Reads a photo (scan check). Same answer shape as askAi, or null.
export async function askAiAboutImage(prompt, file, options = {}) {
  try {
    const photo = await smallJpeg(file);
    const data = await new Promise((ok, fail) => { const r = new FileReader(); r.onload = () => ok(String(r.result).split(",")[1]); r.onerror = fail; r.readAsDataURL(photo); });
    return await askAi(prompt, { feature: "scan", ...options, image: { data, mimeType: photo.type || "image/jpeg" } });
  } catch { return null; }
}

// Chrome's model reads JPEG and PNG only, and a phone photo is far bigger than it needs: shrink it to a
// JPEG at most 1024 px wide or tall. A picture the browser can't open goes as it is (the cloud may read it).
async function smallJpeg(file) {
  try {
    const bitmap = await createImageBitmap(file), scale = Math.min(1, 1024 / Math.max(bitmap.width, bitmap.height));
    const canvas = Object.assign(document.createElement("canvas"), { width: Math.round(bitmap.width * scale), height: Math.round(bitmap.height * scale) });
    canvas.getContext("2d").drawImage(bitmap, 0, 0, canvas.width, canvas.height);
    return (await new Promise((ok) => canvas.toBlob(ok, "image/jpeg", 0.85))) || file;
  } catch { return file; }
}

// What Chrome says about its built-in model: "available", "downloadable", "downloading" or "unavailable".
export async function deviceModelState() {
  try { return typeof LanguageModel === "undefined" ? "unavailable" : await LanguageModel.availability(DEVICE_OPTIONS); } catch { return "unavailable"; }
}

// Chrome only creates (and, the first time, downloads) its built-in model after a click or key press.
// app.js calls this from the first click on the page. onProgress gets 0..1 while the model downloads;
// nothing waits for it: until the model is ready, PREFER_ON_DEVICE answers come from the cloud.
let warmed = false;
export async function warmUp(onProgress = () => {}, again = false) {
  if (warmed && !again) return;
  warmed = true;
  const model = await env.hybridModel(PREFER_ON_DEVICE);
  if (!model?.initializeDeviceModel) return;
  try { await model.initializeDeviceModel((loaded) => onProgress(Math.max(0, Math.min(1, loaded)))); onProgress(1); }
  catch { /* no built-in model in this browser: the cloud answers */ }
}

// ---------- "AI in Beacon": the last 20 answers, kept on this device only (no prompt, no answer text) ----------
const LOG = "beacon.ailog";
export function aiLog() {
  try { return JSON.parse(localStorage.getItem(LOG)) || []; } catch { return []; }
}
function remember({ feature, source, mode }) {
  try { localStorage.setItem(LOG, JSON.stringify([{ feature, source, mode, at: Date.now() }, ...aiLog()].slice(0, 20))); } catch { /* no storage: nothing to show */ }
}

// Web search with the AI isn't free (checked Nov 30: the free project answers 429 "exceeded your quota" to any
// request with the Google Search tool, while plain requests work), so this answers null and the
// callers fall back: scams from what the model knows (marked "not checked"), areas from the researchAreas function.
export async function askAiWithSearch() { return null; }
