# Beacon

**Cloud AI prepares you while you have Wi-Fi. On-device AI helps when your signal is gone.**

Beacon is a travel safety app built around **Firebase AI Logic hybrid inference**. It helps a frightened traveler know what to do, tell family what's happening and ask someone nearby for help, with as few decisions as possible. **iPhone is our lead app and has the most features. Beacon also has web and Android apps.** Built for #BuildHybridAI 2026.

**iPhone, our lead app:** [build guide](ios/README.md) · **Web:** [try it now](https://homeward-6999c.web.app) (desktop Chrome, no sign-up) · **Android:** [build steps](#android)

![Beacon's eight AI jobs on iPhone and in her family's browser, grouped by where each one runs, with how it helps](docs/devpost/0-iphone-night.png)

## Why Beacon needs hybrid AI

A traveler may need help most when there's no signal. Cloud AI can research a new city, but it can't help offline. On-device AI can help offline, but it can't look up what's happening in that city. **Safety needs both, in the right order.**

![Cloud AI prepares on Wi-Fi, the device saves the facts and helps with no signal, then SOS updates sync when it returns](docs/devpost/1-hybrid-over-time.png)

- **At 2 PM, on hotel Wi-Fi, the cloud prepares.** Firebase AI Logic finds scams to watch for, and a Cloud Function with Google Search finds areas to avoid. On iPhone and web, Beacon saves both on the device.
- **At 2 AM, with no signal, the device helps.** With Firebase AI Logic hybrid inference, a supported iPhone can answer questions using those saved areas. It can also make the SOS message clearer. Saved scams power the iPhone's offline scam check, which uses rules. If there's no model, plain rules and messages take over.
- **Private AI jobs never use a cloud model.** Check-in answers, real booking emails, the family's SOS summary and the iPhone's Safe Walk note run only on a device. If there's no model, plain rules or templates take over. ([What this does and doesn't cover](#what-privacy-means-here))
- **The SDK reports where AI ran.** Beacon gets this from the Firebase AI Logic response, not from the mode it asked for. Travelers on iPhone see only the answer. Debug builds can show where it ran.

**Who it's for:** travelers, and the people at home who worry about them.

Our teammate David's sister went to India with no plan, no local numbers and often no signal. Nothing happened, but if it had, she couldn't have reached anyone. Beacon is for that moment, for her and for her family at home.

> Find My shows your mom where you are. Beacon helps her understand what's happening and what to do.

From April 2014 to March 2015, the UK Foreign Office gave serious consular help to 17,058 people ([gov.uk](https://www.gov.uk/government/news/17000-british-nationals-abroad-supported-by-foreign-office-last-year)). That covers many kinds of problems. It shows how many people need help abroad, not how many Beacon could have helped.

## Why iPhone first

- **The model is part of the phone.** Apple's model [downloads automatically](https://firebase.google.com/docs/ai-logic/hybrid/ios/get-started) when Apple Intelligence is turned on, so Beacon doesn't need to add its own. Once it's ready, on-device AI can help without a signal.
- **It works with Gemini.** Firebase AI Logic's `hybridModel` tries Apple's model first, then Gemini. She doesn't have to choose one.
- **It suits Beacon's small jobs.** Apple designed its model for jobs like [summarizing, finding details and improving text](https://machinelearning.apple.com/research/apple-foundation-models-2025-updates). Beacon uses it to make SOS notes clearer, read bookings and shorten directions. `@Generable` returns booking details as Swift data.
- **Help is close by.** Live Activities show SOS and Safe Walk outside the app, and update while Beacon is open. Widgets, shortcuts and Control Center open Beacon. Opening SOS never sends it.

In Firebase's iPhone SDK, on-device requests are text only, can't exceed 4,096 tokens and only run while the app is open. Beacon keeps prompts short, uses Gemini for photos and uses code for safety alerts.

## Hybrid AI on iPhone

On iPhone, Firebase AI Logic connects **Apple's Foundation Models** on the device with **Gemini 3.5 Flash-Lite** in the cloud. The iPhone SDK has no `InferenceMode`. Beacon uses its hybrid, on-device and cloud models to offer the same three choices, and sets one for each job in [`AiModels.swift`](ios/Beacon/AI/AiModels.swift):

```swift
switch mode {
case .preferOnDevice: .hybridModel(primary: .systemModel(), secondary: .geminiModel(name: cloudModel))
case .onlyOnDevice:   .systemModel()
case .onlyInCloud:    .geminiModel(name: cloudModel)
}
```

That's a shortened version. [`AiFeatures.swift`](ios/Beacon/AI/AiFeatures.swift) lists each job's mode and reason. "How is she?" uses its own on-device-only function.

| On iPhone | Where the AI can run | Why | If AI can't answer |
|---|---|---|---|
| **Ask Beacon:** safety questions | **iPhone first, then cloud** | It needs to work offline | Rules use saved facts |
| **SOS message** | **iPhone first, then cloud** | There may be no signal. A plain message is ready before AI responds | Plain message |
| **"How is she?"** | **iPhone only** | The answer includes her location | Plain facts |
| **Real booking email** | **iPhone only**, with structured output | It shows where she's staying | Plain text parser |
| **Safe Walk note** (when **More > Safe walk** uses Beacon's own router) | **iPhone only** | It describes her route | List of streets |
| **Sample booking** | **iPhone first, then cloud** | The booking is made up | Plain text parser |
| **City scams** | **Cloud only**, then saved for offline use | It needs a larger model's knowledge. Marked "not checked" | Scams already saved |
| **Photo scam check** | **Cloud only** | The iPhone SDK can't give photos to Apple's on-device model | Describe it, and saved rules check it |

- **On-device AI comes first, even online.** When a safety question needs AI and Apple's model is ready, Ask Beacon tries it with the saved facts. If they don't cover the question, or the model isn't ready, it can search with `askBeacon` when she's online. If that can't answer, it tries the hybrid model, then rules. Questions about areas to avoid in another named city try our area-research function first.
- **The response says where it ran.** Beacon checks `rawResponse.modelVersion` and saves whether each hybrid answer ran on the device or in the cloud. The main screens don't show this, so travelers only see the answer.
- **AI in Beacon** is a debug screen, off by default. To turn it on in a debug build, add `-showAi YES` under **Product > Scheme > Edit Scheme > Run > Arguments**, then open **More > AI in Beacon**. It lists every feature's mode and reason, whether Apple Intelligence is ready, and where the last 20 logged results came from. It doesn't save questions or answers.
- **Code handles the facts.** On iPhone, the SOS prompt doesn't include her location, the emergency number or the family link. Code adds those afterwards. Code also picks from pre-written steps and chooses the nearest open place to get help. Place searches and walking routes don't use AI.
- **More than chat.** The iPhone app also has Live Activities for SOS and Safe Walk, with the Dynamic Island, plus widgets, a Control Center control and app shortcuts. Opening SOS this way only takes you to the button. It doesn't send anything.

![Our fictional Rio example: hybrid AI turns a short note into a message for family, and Beacon adds steps and a local phrase](docs/devpost/2-sos-three-outputs.png)

## Hybrid AI on web and Android

| AI job | Web | Android |
|---|---|---|
| Ask Beacon | `PREFER_ON_DEVICE` when offline, or if live search can't answer | `PREFER_ON_DEVICE`, then live search if the saved facts don't cover it |
| SOS message | `PREFER_ON_DEVICE` (optional; holding SOS sends a fixed alert without AI) | `PREFER_ON_DEVICE` |
| Photo check | `PREFER_ON_DEVICE` with the photo (on `/rio`) | `PREFER_ON_DEVICE` with the photo |
| "How is she?", real booking emails and the family's SOS summary | `ONLY_ON_DEVICE` | Not on Android yet |
| Red-area warning | Plain code | `PREFER_ON_DEVICE` |
| Sample booking | `PREFER_ON_DEVICE` with structured output | Not on Android yet |
| City scams | `ONLY_IN_CLOUD`, then saved for Ask Beacon (without a "not checked" label) | Cloud with Google Search through Firebase AI Logic, then saved |

- **Web** ([`web/js/ai.js`](web/js/ai.js)): `getGenerativeModel` gets a `mode` for each job and connects Gemini Nano in Chrome with Gemini in the cloud. The **On this computer** or **Cloud** badge on hybrid answers comes from `inferenceSource`. A feature that isn't on the list gets `ONLY_ON_DEVICE`. The booking reader uses the same JSON schema on the device and in the cloud. `initializeDeviceModel()` runs on the first tap, which can start the model download, and Remote Config can change the cloud model.
- **Android** ([`AiModels.kt`](android/app/src/main/java/app/homeward/ai/AiModels.kt)): `OnDeviceConfig(mode = PREFER_ON_DEVICE)` connects Gemini Nano through AICore with Gemini in the cloud, for text and photos. The badges for Ask Beacon, SOS and scans come from `inferenceSource`.
- **The family's SOS summary** runs in their browser, for an SOS from iPhone or Android once it syncs. They see a pre-written version first. The AI version replaces it only if it passes checks in code ([`summary.js`](web/js/summary.js)).

### How it works with live search

Google Search needs a connection, so it can't be part of an offline answer. Beacon uses it in these places, with daily limits on the two Cloud Functions:

- **`researchAreas`** (all three apps) uses Gemini 3.8 Flash with Google Search to find areas to avoid. The server shares the results for up to 14 days. All three apps also save them on the device. At most 20 city searches can start each day.
- **`askBeacon`** (all three apps) uses the same model and Google Search. The web app tries it first when online. iPhone tries its on-device model first when it's ready, and Android tries hybrid AI first. They use `askBeacon` when those can't answer from the saved facts. Each person gets up to 30 tries a day, with 100 in total. If it can't answer, iPhone and web use **Firebase AI Logic hybrid inference**, then rules. Android uses the answer it already got from hybrid AI, or rules if there isn't one.
- **Android city packs and scams** use Google Search through Firebase AI Logic, without a daily limit of their own.

The two functions call Gemini from the server, not through Firebase AI Logic.

## What hybrid AI makes possible

- **Answers when there's no signal:** Ask Beacon tries the device first on iPhone and Android, when its model is ready. On the web, it tries live search when online, and hybrid AI takes over offline. AI and rules can use saved facts. Web AI also uses general knowledge, and rules include fixed advice.
- **Three kinds of help from a few words** (iPhone and Android): hybrid AI writes a clear message for family. After she taps Send, code shows steps to take and a phrase to show someone nearby. The phrase comes from the saved pack. When Beacon knows she's in another country, both apps show it in English.
- **An answer for family without cloud AI:** family can ask "How is she?" if she uses Beacon on iPhone or the web. On-device AI or plain facts write the answer on **her** device when Beacon is open and connected.
- **A clearer SOS for family:** for an SOS from iPhone or Android, a private browser link shows a map, the latest update and what to do once the SOS syncs. On-device AI in **their** browser can write the summary. On the main web app, an SOS sends an alert but doesn't open this live view.
- **A private hotel check** (iPhone and web): on-device AI can read a real booking and find the hotel. Code then checks nearby hospitals and the drive there.

![Her family's question goes to her device, which writes an update, encrypts it and sends it back](docs/devpost/3-how-is-she.png)

### Saved facts and code do the rest

- **The city:** Beacon saves emergency numbers when known and places to get help. All three apps can save areas to avoid. If she saves a real booking or address on iPhone, Beacon can also research that city's areas before she gets there. In a new city, it needs a connection once to recognize where she is before it can use those areas offline. If iPhone or web doesn't know the local number, it shows 112.
- **Walking routes:** most new routes start with a ready-made one. If it crosses an area to avoid, Beacon uses its own router to avoid it when possible. New routes need a connection. Only the web app can save streets for an offline way back.
- **Message status:** Beacon shows what it knows about each alert or text. On iPhone, the traveler presses send in Messages, and iOS doesn't tell apps if a text was delivered.

**Know the limits:**
- Beacon can't send alerts without a connection. Some texts can go over a cell network without internet.
- Near a border, or offline in a new country, Beacon may show the last country's emergency number. **Android's SOS uses her location and mobile network to choose the number, and uses 112 if it knows she has left the saved country but not which number to use. It can still use the saved pack's number within 100 km of that pack, or when her location is old or missing and the phone can't tell which country it's in.**
- Android's city packs, including their numbers and phrases, come from Gemini with Google Search. They need checking before anyone relies on them.
- A place to get help isn't guaranteed to be safe, and neither is an area that isn't marked.

### What privacy means here

"Only on device" means a private AI job never uses a cloud model. It doesn't mean Beacon never uses the internet:

- If Ask Beacon uses cloud AI, it sends the question, saved facts and recent chat on all three apps. The facts can include nearby places and how far away they are. If the SOS message uses cloud AI, iPhone and Android send her name, how to refer to her and what she typed, without adding her location. The main web app sends her name, what she typed, the emergency number and her city when known, but not her exact location. If a photo check uses cloud AI, it sends the photo. Hybrid AI's cloud side uses the Gemini Developer API. On its free tier, Google may use what's sent to improve its products. Private AI jobs never use it.
- Beacon sends location to map services to find places and routes. The hotel check sends the booking's address, or its city and country, to map search. Beacon also shares location with family during an SOS.
- On iPhone, after she saves a real booking or address, Beacon sends its coordinates to a map service to find the city. It can then send the city and country to our area-research function, which can use cloud AI. That doesn't include the booking text or exact address.
- Looking up a street name for a check-in also sends coordinates to a map service, but no cloud AI writes the answer.
- Check-in answers are encrypted for the browser that asked, and regular saved updates (iPhone and web) are encrypted with a key in the family link. Anyone with the full link can open those updates. Firestore can't read either one. **Live SOS updates aren't encrypted this way.** People who open the family link can see them, with access controlled by Firestore rules.

## Google technology, and how we worked around the limits

**What we used:**
- **AI:** Firebase AI Logic hybrid inference on all three apps, Gemini Nano in Chrome and through Android AICore, Gemini 3.5 Flash-Lite, Gemini 3.8 Flash with Google Search, and Gemini on Agent Platform with Google Search (Android).
- **Firebase and Google Cloud:** App Check with reCAPTCHA Enterprise, Remote Config (web), Authentication, Firestore (with offline writes that sync later) and its Security Rules, Cloud Functions, Cloud Messaging, Hosting and Secret Manager.
- **Other Google services:** Gmail API with Google Identity Services (web; only approved test accounts can connect for now), Google Maps links (locations on all three apps, driving on the web) and Google Fonts (web).

| What got in the way | What we built |
|---|---|
| Google Search can't run offline, and our AI project returned a quota error for it | Search while online, save the results and use them offline later |
| Gemini usually skipped the search when we asked for JSON right away | First, get a plain answer backed by web pages. Then turn it into JSON. Beacon keeps an area found by Search only if Google's search data links a page to a sentence naming it |
| The Google Routes terms we checked on Nov 25 didn't fit our offline maps | Our own OpenStreetMap router, with Google Maps links for live driving on the web |
| On iPhone, the SDK can't give photos to Apple's model | A clear cloud-only photo check, with saved rules for offline use |
| The iPhone SDK has no `InferenceMode` | The SDK's hybrid, on-device and cloud models give us the same three choices, with one set for each job |
| Search and hybrid AI needed different setups | Hybrid AI's cloud side has its own Firebase project. Google Search runs in Cloud Functions, or through Agent Platform for Android's city packs |
| On-device AI only runs while the app is open on screen | Code, not AI, decides when to send safety alerts, so they don't need a model. This doesn't add background protection: Beacon still needs to be open |
| Gmail is online, but bookings are private | The browser gets the email, and only on-device AI can read real bookings |

## For judges: see hybrid AI in action

**On iPhone** (our lead app): follow [ios/README.md](ios/README.md). You'll need `BeaconAI-Info.plist` from an AI project and a registered App Check debug token to use Firebase AI Logic's cloud side. Without that file, the app uses Apple's model directly, or plain rules, so **you won't see Firebase hybrid inference**. To run the on-device model on an iPhone, you need one with Apple Intelligence turned on.

1. In Xcode, add `-showAi YES` under **Product > Scheme > Edit Scheme > Run > Arguments**. Run Beacon and ask a safety question.
2. Open **More > AI in Beacon** to see each feature's mode and whether recent answers came from the device, the cloud or saved rules.
3. Once Apple Intelligence is ready, turn on airplane mode (and turn off Wi-Fi), then ask again. [See what we've tested so far.](#what-weve-seen-working)

**On the web** (no build needed):

1. Open **https://homeward-6999c.web.app** in desktop Chrome 139 or later. Finish setup with a name and a contact (the test number +1 212 555 0100 works), and allow location. Don't tap **Text them the link**. Ask a safety question. While you're online, the badge usually says **Cloud** or **Cloud · searched the web**.
2. In `chrome://flags`, turn on `#prompt-api-for-gemini-nano` and `#prompt-api-for-gemini-nano-multimodal-input`, then restart Chrome. The model needs about 22 GB of free space.
3. Open Beacon again. Go to **More > AI in Beacon** and download the model if asked. Wait until it says the model is ready. If the screen doesn't update, go back and reopen it.
4. Go back to the map. **Turn Wi-Fi off without closing Beacon**, then ask "What should I do if someone follows me?" The badge should say **On this computer**.
5. Go back to **AI in Beacon** to see that answer in the list. Live search answers aren't in this list.
6. Turn Wi-Fi back on. Finish setup at [`/rio`](https://homeward-6999c.web.app/rio) and try **Scan** with a photo. Or open [`/demo`](https://homeward-6999c.web.app/demo) to replay a made-up SOS on the family page. `/demo` doesn't send alerts or include "How is she?"

**On Android:** follow the [build steps](#android). Phones with Gemini Nano (Pixel 9 or newer and recent Samsung flagships) can use on-device AI. The emulator uses the cloud.

### What we've seen working

| App | What we saw |
|---|---|
| **iPhone** (simulator on an Apple silicon Mac, Nov 29) | **On device:** the SDK reported this for two Ask Beacon answers, using the Mac's Apple model. An earlier check saw the simulator refuse that model, so results can vary. **Cloud:** city scams and a photo check |
| **Web** (Chrome 158 on a Mac, Nov 28) | **On device:** Ask Beacon, the booking reader with JSON, and a photo of a sign. **Cloud:** city research. This was before we added live search to Ask Beacon |
| **Android** (emulator) | **Cloud:** Ask Beacon. The emulator doesn't have Gemini Nano |

We haven't yet seen on-device AI work on a real iPhone or Android phone. We also haven't tested the iPhone's private AI jobs ("How is she?", real bookings and the Safe Walk note) with Apple's model.

For more on how the apps are built, see [ARCHITECTURE.md](ARCHITECTURE.md).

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
- For cloud AI answers: `AI_API_KEY`, `AI_APP_ID` and `AI_PROJECT_ID` in `android/local.properties`, from the AI project's Android app (the separate Firebase project Beacon uses for hybrid AI). Each install prints an App Check debug token for that project in Logcat; register it there too. Without them the on-device model and the plain rules still answer.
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

Until a token is registered, cloud calls are refused. The apps still work: the on-device model can answer if it's available. Otherwise, Ask Beacon uses plain rules and the SOS uses a plain message. Android uses debug tokens in every build for now.

## What the three apps share

`shared/` holds the data shapes, the demo pack for Lapa, a demo incident, the prompt texts and nine files of test vectors. Each platform's unit tests run the vectors, so zones, the place picker, the messages and the incident state machine give the same answers everywhere.

## Status (Nov 30, 2026)

- **iPhone (our lead app):** Ask Beacon, SOS, family links and check-ins, areas to avoid, Safe Walk, the hotel check, city scams, the photo scam check and AI in Beacon. It also has Live Activities with the Dynamic Island, widgets, a Control Center control and app shortcuts. Not every part has been tested on a real iPhone or with live Firebase.
- **Web:** the full traveler app, the family page, `/rio` and `/demo`. The main app no longer links to the photo scam check, but `/rio` still has it.
- **Android:** setup, city packs, maps and walking routes, red-area warnings, Ask Beacon, SOS with text messages, location updates, the family link and scans. Tested on an emulator, not a real phone.
- **Not built yet:** Android's "How is she?", booking reader and Safe Walk note, and listening or automatic safety checks.
- **Needs a real phone to test:** on-device AI on iPhone and Android, Messages on iPhone, and sending texts on Android.

The [original plan](docs/specs/2026-11-25-beacon-full-app-plan.md) explains the early decisions, but its status is out of date.

Design: Figma file "Beacon v2" (exported screens in `docs/beacon-demo/img/`). Team: David Frumgarzts (design), Alwis Lim and Julia (tech).

Map and places: © OpenStreetMap contributors (ODbL), credited on the map screens.

## License

Apache 2.0
