# Beacon

**Safety help that still works when your signal doesn't.** Beacon gets your phone ready while you have Wi-Fi, so it keeps you safe when you don't. Built for #BuildHybridAI 2026 (Firebase AI Logic).

**Try it:** https://homeward-6999c.web.app (desktop Chrome, no sign-up).

**Who it's for:** travelers, and the people at home who worry about them.

**Prepare online, rely on it offline:** while there's Wi-Fi, the cloud model fills the phone with what a city needs (scams, areas to avoid, the way to help). With no signal, the on-device model answers from that. Private things, like her location, never go to a cloud model.

![What the cloud prepares, what the device answers, what never leaves the device](docs/hybrid-split.svg)

In one year the UK Foreign Office gave serious consular help to 17,058 British travelers abroad ([gov.uk, 2014/15](https://www.gov.uk/government/news/17000-british-nationals-abroad-supported-by-foreign-office-last-year), the latest year it states as one total).

After the army, my sister went to India with no plan, no local numbers and often no signal. Nothing happened,
but if it had, she couldn't have reached anyone. Beacon is for that moment, for her and for the family at home.

> Find My tells your mom where you are. Beacon tells her what's happening and what to do.

Beacon is three native apps on one Firebase project: **Android**, **iOS** and **Web** (desktop Chrome). The code package (`app.homeward`) and the Firebase project id still carry the project's first name, `homeward`.

## What it does

- **Red-zone warnings on the walk home (offline):** the map buzzes when you head toward a red area at night, says why, and shows the nearest open place to get help. In Lapa, Rio, the map is an illustrated one; everywhere else it is a real street map.
- **Ask Beacon (on-device AI, cloud fallback):** a chat that answers from the city's safety pack: "What's the police number?", "Is this area OK now?". It only uses saved facts and never guesses a phone number. With no AI at all, plain rules answer from the same facts.
- **Hold for SOS:** hold the red button, say what's happening in a few words. The phone's AI rewrites them into one clear sentence; the app adds your location, the time, a map link and what to do. You check it, then it goes to your trusted contacts.
- **Honest delivery:** the app says "Saved on your phone", "Sent to Mom" or "Mom knows", and only says "knows" when the message was reported delivered. With no signal the message waits on the phone and goes out when signal returns.
- **While the SOS is on:** a checklist for your situation, one tap to call the local emergency number, the nearest open place, a phrase in the local language to show someone nearby, and location updates to your contacts (after 200 m or 5 minutes). "I'm safe now" ends it and tells them.
- **Family view (web):** the SOS text carries a link. A contact opens it in a browser and follows the incident live: a map, how old the last position is, what happened, the local emergency numbers, and a short "what should I do?" written on their own computer.
- **Safety pack (cloud):** Gemini with Google Search researches the city: police and ambulance numbers, your embassy, emergency phrases, and areas by time of night. Places to get help (police, hospitals, pharmacies, 24h gas stations) come from **OpenStreetMap**, so they're real, not AI guesses.
- **Safety photos (on-device AI):** snap a taxi plate; the phone reads it offline and sends it to family when you're back online.

## How Beacon uses hybrid AI

Every AI answer in Beacon goes through **Firebase AI Logic's hybrid inference**: one call, and the SDK runs it on the device or in the cloud. Beacon picks the mode for each feature on purpose, and shows where each answer really ran.

**The rule:** on the device by default, on the device only when it's private, in the cloud only when the task needs a big model.

| Feature | Where in code (web) | Mode | Why |
|---|---|---|---|
| Ask Beacon | `web/live/js/app.js` | `PREFER_ON_DEVICE` | Must work with no signal; the cloud helps when the device has no model |
| SOS message rewrite | `web/live/js/app.js` | `PREFER_ON_DEVICE` | Seconds matter and the signal may be gone |
| Scam photo check | `web/live/js/scan.js` | `PREFER_ON_DEVICE`, with the photo | Works at the ATM with no data; the photo stays on the device when it can |
| Check-in answer ("How is she?") | `web/live/js/answering.js` | `ONLY_ON_DEVICE` | Her location never goes to a cloud model |
| Booking reader (real emails) | `web/live/js/bookingflow.js` | `ONLY_ON_DEVICE`, JSON schema | Emails stay on the device |
| Booking reader (sample) | `web/live/js/bookingflow.js` | `PREFER_ON_DEVICE`, JSON schema | Made-up text, so the cloud may help |
| Family summary | `web/js/summary.js` | `ONLY_ON_DEVICE` | Her location and updates stay on the family's computer |
| Scams reported in a city | `web/live/js/city.js` | `ONLY_IN_CLOUD` | Needs a big model's knowledge; done once online, saved for offline |
| Areas to avoid | `researchAreas` Cloud Function | Server, cloud | Reads several web sources; saved for offline |

The last two are the "prepare online, rely on it offline" half: the cloud fills the phone while there's Wi-Fi, and the on-device model answers from it later.

How it's built (web, [`web/js/ai.js`](web/js/ai.js), about 180 lines):

- **One way to make a model:** `getGenerativeModel(getAI(app, { backend }), { mode, inCloudParams, onDeviceParams })`. There is no hand-made switch between device and cloud. The mode map is the `FEATURES` table at the top of the file.
- **The badge is never guessed.** "On this computer" or "Cloud" under an answer comes from `result.response.inferenceSource`. No badge means Beacon's plain rules answered.
- **The on-device model starts from a tap:** `initializeDeviceModel()` on the first tap, with a small progress line while Chrome downloads it. Nothing waits for it.
- **More than text on the device:** the scam check sends the photo (`inlineData`, shrunk to a JPEG); the booking reader asks for JSON with a schema (`responseConstraint` on the device, `responseJsonSchema` in the cloud).
- **Private means private:** `ONLY_ON_DEVICE` features make no model call at all when Chrome has no model; they use plain rules.
- **Every feature works with no AI.** When no model answers, `askAi` returns null and the caller uses its plain rules.
- **The cloud model's name comes from Remote Config** (`cloud_model`, default `gemini-3.5-flash-lite`).
- **What the cloud costs:** the hybrid model's cloud side uses the Gemini Developer API's free tier, in a separate Firebase project used only for AI. One part is paid: researching the areas to avoid in a city uses Gemini with Google Search grounding, capped at 20 cities a day in the `researchAreas` Cloud Function.
- **"AI in Beacon" screen** (Home > Edit > AI in Beacon): the on-device model's state, the last 20 answers with where each ran, and this mode map. Kept on the device; no question or answer is stored.

Android (`android/.../ai/AiModels.kt`) uses the same API with `OnDeviceConfig(mode = PREFER_ON_DEVICE)` (Gemini Nano through AICore); iOS (`ios/Beacon/AI/AiModels.swift`) uses `hybridModel(primary: .systemModel(), secondary: .geminiModel(...))` (Apple Foundation Models). Both read where the answer ran from the SDK's response, and both use the same free AI project for the cloud side, as a second Firebase app. One thing is not free: on the phones, researching a new city uses Gemini with Google Search, which has no free quota, so that single call stays on the main project's Agent Platform backend.

### For judges: see it run on your computer

1. Open **https://homeward-6999c.web.app** in desktop Chrome (139 or later). No sign-up. Ask Beacon something: the answer is marked **Cloud**.
2. Turn on Chrome's built-in model: in `chrome://flags` enable `#prompt-api-for-gemini-nano-multimodal-input` and `#prompt-api-for-gemini-nano`, then restart Chrome. (Chrome needs about 22 GB of free disk space for the model.)
3. Open Beacon again and tap anywhere. A line at the bottom shows the model downloading. Or open **AI in Beacon** and press **Download the model**.
4. When it says the model is ready, ask again: the answer is marked **On this computer**.
5. Turn Wi-Fi off and ask again. It still answers, on this computer.
6. Open **Edit > AI in Beacon** to see the last answers, where each one ran, and why each feature uses its mode.

On a phone:

- **Android:** build and install with the three commands under [Android](#android) below (there is no Play Store listing). A phone with Gemini Nano (Pixel 9 or newer, recent Samsung flagships) answers on the device; other phones and the emulator answer from the cloud, and the badge says which.
- **iOS:** build with Xcode as in [ios/README.md](ios/README.md) (there is no TestFlight build). An iPhone with Apple Intelligence answers on the device; the simulator can't run Apple's model, so it answers from the cloud.
- Debug builds use App Check's debug provider: each install prints a token to register, as described under [App Check](#app-check-needed-before-any-cloud-ai-call-works). Until it is registered the cloud refuses, and the on-device model and the plain rules still answer.

**Seen on real hardware (Nov 28, 2026):** desktop Chrome 158 on a Mac, on the live site. Ask Beacon, the booking reader (JSON with the schema) and a photo of a sign were answered on the computer by Chrome's built-in model; city research was answered by the cloud. Android (emulator) and iOS (simulator) answered Ask Beacon from the cloud through the same free AI project, with the "Cloud" badge; neither has been seen answering on the device on a real phone yet.

The model only rewrites or answers from text it is given. Phone numbers, places, coordinates and links come from the saved pack or from code, never from model output. See [ARCHITECTURE.md](ARCHITECTURE.md).

## Repo layout

| Folder | What | Build tool |
|---|---|---|
| [`android/`](android/) | Android app (Kotlin, Compose). A Gradle project: `android/app/` is the module | Gradle (`android/gradlew`) |
| [`ios/`](ios/) | iOS app (SwiftUI) | Xcode (`ios/Beacon.xcodeproj`) |
| [`web/`](web/) | Web app for desktop Chrome, plus `web/live/` (Beacon live) and `web/ny/`. No build step | none to run; `npm` for tests |
| [`shared/`](shared/) | What all three apps share: data shapes, demo fixtures, AI prompt texts, test vectors | read by each platform's tests |
| [`backend/`](backend/) | Server-side code all three apps use: `backend/firebase/` (Firestore rules and their tests), `backend/functions/` (Cloud Functions, e.g. sending texts) | Firebase CLI, `npm` |
| [`docs/`](docs/) | Design rules, specs, demo material | |

`firebase.json` and `.firebaserc` stay at the repo root: the Firebase CLI only hosts a folder inside the one holding `firebase.json`, and it points at `web/`, `backend/firebase/` and `backend/functions/` from there. New logic that more than one app needs goes into `shared/` (data, prompts, test vectors) or `backend/` (code that runs on a server), not into one app's folder.

## Build and run each platform

| Platform | Build / test | Run |
|---|---|---|
| Android | `cd android && ./gradlew testDebugUnitTest assembleDebug` | `adb install -r android/app/build/outputs/apk/debug/app-debug.apk` |
| iOS | `xcodebuild test -project ios/Beacon.xcodeproj -scheme Beacon -destination 'platform=iOS Simulator,name=iPhone 17'` | open `ios/Beacon.xcodeproj` in Xcode, Run |
| Web (Chrome) | `cd web && npm install && npx vitest run` | `python3 web/serve.py`, open http://localhost:4173 in Chrome |
| Backend | `cd backend/firebase && npm install && npm test`; `cd backend/functions && npm test` | `firebase deploy --only hosting,firestore,functions --project homeward-6999c` (from the repo root) |

Details for each are below and in each folder's README.

### Android

Gradle here needs Java 17 or 21 (not a newer one; `openjdk@17` works the same way):

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home ANDROID_HOME=~/Library/Android/sdk
```

```bash
cd android && ./gradlew test assembleDebug
```

```bash
~/Library/Android/sdk/platform-tools/adb install -r android/app/build/outputs/apk/debug/app-debug.apk
```

- In Android Studio, open the `android/` folder (not the repo root).
- `android/app/google-services.json` must be on disk (Firebase console > Project settings > the Android app, package `app.homeward`). It is git-ignored.
- On an emulator, debug builds run in **Test mode: no real SMS**: nothing is sent, and each text is shown as sent, then delivered, so the screens can be checked. Release builds always use the real sender.
- On-device AI needs a phone with Gemini Nano (Pixel 9 or newer, recent Samsung flagships). Emulators have none and fall back to the cloud.
- For cloud AI answers: `AI_API_KEY`, `AI_APP_ID` and `AI_PROJECT_ID` in `android/local.properties`, from the AI project's Android app (the Firebase project with no billing that Beacon uses only for AI). Each install prints an App Check debug token for that project in Logcat; register it there too. Without them the on-device model and the plain rules still answer.
- Optional: `CARTO_KEY=your_key` in `android/local.properties` for the Google Maps-like map style. Without it the app uses plain OpenStreetMap tiles.
- A recorded walk for demos: `./docs/demo/play-route.sh` plays it into a running emulator.

### iOS

See [ios/README.md](ios/README.md): `xcodebuild` and `xcrun simctl` commands, signing with a free Apple ID, what is built.

### Web

See [web/README.md](web/README.md). In short: `python3 web/serve.py`, then open http://localhost:4173 in desktop Chrome. `/demo` shows the family view with a made-up incident.

### Backend

Firestore rules, their tests and the deploy command are in [backend/firebase/README.md](backend/firebase/README.md). Cloud Functions are in [backend/functions/](backend/functions/). The data layout is in [shared/schema/README.md](shared/schema/README.md).

### App Check (needed before any cloud AI call works)

App Check is enforced for Firebase AI Logic. The hosted web app needs nothing from you: it uses reCAPTCHA Enterprise. Each debug install of a phone app prints its own debug token once; paste it in Firebase console > App Check > Apps > that app's menu > Manage debug tokens, in the AI project (the hybrid model's cloud side) and in the main project (city research, the family link).

- Android: Logcat, tag `FirebaseAppCheck` (it also prints a ready-made `firebase appcheck:debugtokens:create ...` command).
- iOS: the Xcode console, line `Firebase App Check debug token: ...`.
- Web: Chrome's DevTools console on localhost, line `Firebase App Check debug token: ...`.

Until a token is registered the apps still work: answers come from the plain rules and the SOS uses the plain sentence, marked "No AI".

## What the three apps share

`shared/` holds the data shapes, the demo pack for Lapa, a demo incident, the prompt texts and nine files of test vectors. Each platform's unit tests run the vectors, so zones, the place picker, the messages and the incident state machine give the same answers everywhere.

## Status (Nov 25, 2026)

- **Android:** opening story, setup, safety pack, illustrated and street maps, red-zone warning, Ask Beacon, Hold for SOS with the incident engine, honest SMS delivery with an outbox, location updates, the family link, Firestore sync, "I'm OK", safety photos, police call. Checked on an emulator; not yet on a real phone.
- **Web:** the traveler flow, the family view and `/demo`.
- **iOS:** setup, Home on Apple Maps, Ask Beacon, SOS through Messages with Firestore sync, Family and alerts, areas to avoid and police red zones in any city, Safe Walk, hotel booking check, city scams and a scam photo check (photos go to cloud AI), the AI in Beacon log, Live Activities with the Dynamic Island, widgets, a Control Center control and app shortcuts. Built; not every part has been tested on a real iPhone or against live Firebase.
- **Not built yet:** Android's Quick Settings tile, widget and Safe Walk; listening and safety checks (the state machine already handles them); the web trip planner.
- **Needs real hardware to prove:** Gemini Nano on Android and the "On device" badge, real SMS sending and delivery reports, Apple's on-device model and the Messages composer on an iPhone.

The plan, what was verified and how, and what is still open are in [docs/specs/2026-11-25-beacon-full-app-plan.md](docs/specs/2026-11-25-beacon-full-app-plan.md).

Design: Figma file "Beacon v2" (exported screens in `docs/beacon-demo/img/`). Team: David Frumgarzts (design), Alwis Lim and Julia (tech).

Map and places: © OpenStreetMap contributors (ODbL), credited on the map screens.

## License

Apache 2.0
