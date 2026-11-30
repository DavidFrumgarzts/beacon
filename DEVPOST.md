# Beacon

**Safety help that still works when your signal doesn't.**

[Try Beacon in desktop Chrome](https://homeward-6999c.web.app) · [Source code](https://github.com/DavidFrumgarzts/beacon) · [Demo video](https://www.youtube.com/watch?v=NP3bX4Re6x0)

## Inspiration

Our teammate David's sister traveled through India without local emergency numbers and often without a signal. She came home safely. But the question stayed with us: if she had felt unsafe, could she have found help, told her family what was happening, and explained it to someone nearby?

A location dot cannot answer those questions. Under stress, even composing a message or choosing whom to call can be hard. We built Beacon to do the preparation before a trip and reduce the decisions a traveler faces during an incident.

Cloud AI can research an unfamiliar city but disappears with the connection. On-device AI can help without a connection but cannot look up a new city's current information. **Beacon uses Firebase AI Logic's hybrid inference to make those strengths useful at different times:** research while connected; save the facts; use a local model to turn them into help when connectivity fails.

## What it does

Beacon is a travel safety app for iPhone, Android and desktop Chrome. While the traveler is connected to hotel Wi-Fi, Beacon prepares and saves information about the city. Later, out and about without data, they can ask a question using those saved facts or hold SOS and describe what is happening in a few words.

**One note produces three kinds of help:**

1. **For the traveler:** a short checklist, a local emergency call button and nearby places to seek help.
2. **For trusted contacts:** a clear incident message with a timestamp, location when available, and later updates.
3. **For someone nearby:** a large local-language phrase from the saved city pack.

Family alerts are push notifications. Each family member opens the family link and turns on alerts; on an iPhone, they first add the page to the Home Screen. Without internet, nothing reaches family: an SOS alert waits on the phone for up to a day, until Beacon is running and online. Beacon distinguishes **not sent yet** from **sent**; it cannot tell whether anyone saw the alert. The family can open a private web link to follow the last reported position and its age.

| The three-output design | The active iPhone SOS screen |
| --- | --- |
| ![Three outputs from one SOS note](https://raw.githubusercontent.com/DavidFrumgarzts/beacon/main/docs/devpost/2-sos-three-outputs.png) | ![Traveler actions, nearby police station and Portuguese help card in the iPhone simulator](https://raw.githubusercontent.com/DavidFrumgarzts/beacon/main/docs/devpost/screenshots/04-06-actions-place-help-card-presentation.png) |

The call button, nearby police station, three steps and Portuguese phrase put the next action in front of the traveler.

| Area information on the iPhone | A route to a nearby police station |
| --- | --- |
| ![Rio map with an area marked avoid at night](https://raw.githubusercontent.com/DavidFrumgarzts/beacon/main/docs/devpost/screenshots/01b-city-map-rua-dos-invalidos.png) | ![iPhone route to 5th police station with the area to avoid visible nearby](https://raw.githubusercontent.com/DavidFrumgarzts/beacon/main/docs/devpost/screenshots/02-being-followed-opens-police-route.png) |

Beacon also offers Ask Beacon for questions grounded in saved city facts, walking routes around known areas to avoid when possible, with an in-app walking map, scam checks, booking extraction, and a family “How is she?” request. Those features support the same incident journey: prepare relevant context, make the next action easier, and keep the family informed.

![Ask Beacon answering from saved Rio facts on iPhone](https://raw.githubusercontent.com/DavidFrumgarzts/beacon/main/docs/devpost/screenshots/08-ask-beacon-saved-facts.png)

Ask Beacon answers an area question and retrieves police and ambulance numbers from the saved pack.

## How we built it

### Hybrid AI over time

| The hybrid timeline | The prepared city on iPhone |
| --- | --- |
| ![Online research saved for offline use](https://raw.githubusercontent.com/DavidFrumgarzts/beacon/main/docs/devpost/1-hybrid-over-time.png) | ![Rio safety pack with mapped areas, saved places and emergency facts in the iPhone simulator](https://raw.githubusercontent.com/DavidFrumgarzts/beacon/main/docs/devpost/screenshots/01-city-prepared.png) |

**Before the trip:** Gemini with Google Search researches areas and common scams. Beacon checks that researched area claims have web sources, then saves a compact city pack. Emergency numbers and place coordinates come from stored records and OpenStreetMap, not from the incident model's imagination. In Android's researched city packs, Gemini with Google Search supplies the numbers, so they need checking.

**During the trip:** Firebase AI Logic runs short jobs against selected saved facts. On supported iPhones, the local model is Apple's Foundation Models; on compatible Android devices and desktop Chrome, it is Gemini Nano. Ask Beacon answers from relevant saved numbers, areas, places and recent conversation. SOS AI cleans up a rushed note; code adds location, time, link and emergency number. A model never decides whether an alert was sent, and the SOS model never supplies an emergency number.

**When a connection returns:** Firestore syncs queued incident updates. Instead of flooding the family with old positions, Beacon sends the latest position with a count of points recorded during the gap.

| Job | Model choice | Why it runs there |
| --- | --- | --- |
| City areas and scams | Cloud Gemini with Search where needed | Discover information before the traveler loses connectivity. |
| Ask Beacon and SOS rewrite | Device first, cloud fallback when available; web Ask Beacon tries live Search first when online | Respond from saved facts offline; retain a cloud option on unsupported devices. |
| Real booking, “How is she?” and family summary | Device only | Keep their AI processing local; use saved facts or a template if no local model is ready. |
| Photo checks | Device first where supported; cloud on iPhone | Use multimodal local inference where available and disclose cloud use otherwise. |
| Emergency numbers, places, routing, dispatch and alert status | Deterministic code and saved records | Keep the incident model from controlling safety-critical facts and transport. |

**The boundary is explicit:** “device first” can send a prompt to cloud AI when the local model is unavailable. “Device only” cannot. Normal screens don't show where AI ran. For testing, a hidden **AI in Beacon** screen (iPhone debug builds with `-showAi YES`, web with `?showAi`) shows each job's mode and recent inference locations without storing prompt or answer text.

### Platform-specific implementation

- **iPhone:** SwiftUI, MapKit, ActivityKit and Firebase AI Logic's `hybridModel(primary: .systemModel(), secondary: .geminiModel(...))`. Device-only jobs use the system model; cloud-only research uses Gemini. The on-device path is text only, limited to 4,096 tokens per request and foreground execution. Beacon selects a short set of relevant city facts rather than passing an entire guide.
- **Android:** Kotlin and Jetpack Compose, Firebase AI Logic inference modes, an offline outbox, local places, and push alerts to family when online. Gemini Nano requires a supported device and ready model.
- **Web:** desktop Chrome's built-in model through Firebase AI Logic, a locally saved pack, a hosted traveler app and a browser-based family view. Chrome local inference requires a supported version, flags/configuration and model download; mobile Chrome is not the demonstrated target.
- **Backend:** Firestore and security rules for trip and update data; Cloud Functions for research, alerts and limits; Authentication, App Check and Hosting. Source checking is performed before a researched area is saved.

### The calls and boundaries behind the experience

**Three choices on iPhone.** Firebase AI Logic's iOS SDK does not expose the Android/web `InferenceMode` enum. In [`AiModels.swift`](https://github.com/DavidFrumgarzts/beacon/blob/main/ios/Beacon/AI/AiModels.swift), Beacon maps each job to a model configuration; [`AiFeatures.swift`](https://github.com/DavidFrumgarzts/beacon/blob/main/ios/Beacon/AI/AiFeatures.swift) records the choice and its reason:

```swift
switch mode {
case .preferOnDevice: .hybridModel(primary: .systemModel(), secondary: .geminiModel(name: cloudModel))
case .onlyOnDevice:   .systemModel()
case .onlyInCloud:    .geminiModel(name: cloudModel)
}
```

Ask Beacon and the SOS rewrite use device-first hybrid inference. A real booking and the traveler's reply to “How is she?” use the system model only. City scams use a cloud model and are saved for later use. iPhone photo checks use the cloud because this iOS on-device path is text only. The booking extractor returns defined fields with Swift `@Generable`; web constrains the corresponding output with `responseConstraint` and `responseJsonSchema`.

**Web and Android.** [`web/js/ai.js`](https://github.com/DavidFrumgarzts/beacon/blob/main/web/js/ai.js) passes a `mode` to Firebase AI Logic's `getGenerativeModel`; it uses `PREFER_ON_DEVICE` for appropriate questions, SOS rewrites and supported photos, `ONLY_ON_DEVICE` for private jobs, and `ONLY_IN_CLOUD` for city scams. `initializeDeviceModel()` can begin the Chrome model download after the first interaction. [`AiModels.kt`](https://github.com/DavidFrumgarzts/beacon/blob/main/android/app/src/main/java/app/homeward/ai/AiModels.kt) configures `OnDeviceConfig(mode = PREFER_ON_DEVICE)` for Android's Gemini Nano/AICore path with cloud fallback. For testing, the web and Android logs read `inferenceSource`; iPhone reads `rawResponse.modelVersion`.

**Search is a separate online stage.** The `researchAreas` Cloud Function uses Gemini 3.8 Flash with Google Search to research a city and share recent results. All three apps can use the `askBeacon` function for live Search when online. Web tries it first, then Firebase AI Logic hybrid inference and saved rules. iPhone tries Apple's model first when ready, then `askBeacon`, hybrid inference and saved rules. Android tries hybrid inference first, then `askBeacon` and saved rules. Those two server functions call Gemini outside Firebase AI Logic. Android city-pack research uses Google Search through Firebase AI Logic. This distinction matters: the hybrid SDK powers the incident-time model path, while grounded server research prepares facts ahead of time.

**Safety and privacy gates.** SOS prompts do not ask a model for coordinates, emergency numbers or contact links; application code supplies those after the rewrite. Code chooses nearby place records and fixed actions. Researched areas need source-backed claims before saving. The family summary starts with a fixed version and only substitutes a local AI summary if [`summary.js`](https://github.com/DavidFrumgarzts/beacon/blob/main/web/js/summary.js) accepts it. “Device only” protects that AI request from cloud-model fallback; map lookups and sending a contact update are separate network actions.

### Feature-by-feature hybrid design

| Feature | iPhone | Web / Android | What happens if the model or connection fails |
| --- | --- | --- | --- |
| **Ask Beacon** | Device first with short saved context; then live `askBeacon` Search online, then hybrid | Web tries live `askBeacon` Search online before hybrid inference; Android tries device-first hybrid, then `askBeacon` | Saved-fact rules answer numbers and known places. |
| **SOS rewrite** | Device-first hybrid | Device-first hybrid where offered | The original plain message is ready without waiting for AI. |
| **Booking reader** | Device only for personal booking details | Web is also device only; only the made-up sample can use the cloud, with the same JSON schema. Android does not yet offer this feature | A text parser extracts basic details. |
| **“How is she?”** | The traveler's device only, while the app is open and online | Web traveler device only; not yet on Android | Send a plain factual update. |
| **Family SOS summary** | Generated on the family's supported browser, device only | Supported browser only | Show the prewritten summary. |
| **Photo scam check** | Cloud model; Apple's local text-only path cannot inspect the image | Device-first multimodal model where supported | Traveler can describe the image and compare with saved scam rules. |
| **City scams** | Cloud only; saved afterward | Cloud only, then saved | Previously saved scams remain available offline. |

The local-language help card, emergency-call button, nearby places and route calculation use saved facts and application logic. They benefit from the earlier cloud preparation, but do not each make an unnecessary model call during an incident.

### What is saved, refreshed, and shared

| Data | Refresh or retention rule | Offline or family use |
| --- | --- | --- |
| Researched areas | City cache checked again after 14 days online; shared research can be retained for up to 14 days, or 6 hours when Search did not run | Select relevant areas and their hours for an offline question. |
| Common scams | City data can be checked for new items after a day online | Compare a traveler's description with the saved list. |
| Places to seek help | Nearby place search covers roughly 2.5 km and can refresh after a move beyond 1.5 km from its center | Show a nearby police station, hospital or pharmacy from map records. |
| Local phrases and emergency facts | Included in the saved city pack | Provide the help card and call button without asking a model to invent either. |
| Incident and family updates | Local outbox/Firestore offline writes sync when connectivity returns | Show a last known position with a timestamp; avoid replaying every stale point as a fresh alert. |

For a local question, Beacon selects a short context—relevant emergency numbers, nearby places, area hours, phrases and recent exchanges—rather than stuffing the whole city into a prompt. This is tailored to the local model's input limits. Cache age and source quality still matter: an old pack is useful context, not a guarantee that a place remains open or an area is safe.

### Google and Firebase services

| Service or API | Specific job in Beacon |
| --- | --- |
| **Firebase AI Logic** | Runtime hybrid, device-only and cloud-only model calls across iPhone, web and Android. |
| **Gemini 3.8 Flash + Google Search** | Grounded city-area research through `researchAreas`; live answers on all three apps through `askBeacon`. |
| **Gemini 3.5 Flash-Lite** | Cloud side of supported hybrid calls and compact city/scam output. |
| **Cloud Functions** | Search orchestration, alerts and per-day limits; `researchAreas` permits up to 20 new city researches a day, and `askBeacon` allows 30 tries per person and 100 in total. |
| **Cloud Firestore + Security Rules** | Incident records, offline writes, family questions and replies, and shared research. |
| **Firebase Authentication + App Check** | Anonymous entry and protection of Firebase-backed requests; web App Check uses reCAPTCHA Enterprise. |
| **Cloud Messaging + Hosting** | Browser alerts and the traveler/family web pages. |
| **Remote Config + Secret Manager** | Web cloud-model configuration and server-side secret storage. |
| **Gmail API + Google Identity Services** | Optional booking discovery on web for approved test accounts; real booking text goes to a device-only AI job. |
| **OpenStreetMap + map services** | Real place geometry, route and address lookups; these are separate from the AI inference path. |

### Engineering workarounds and verification

| Constraint we encountered | Implementation response |
| --- | --- |
| A JSON-formatted Gemini reply could look grounded even when Search was skipped. | `researchAreas` separates Search discovery from list generation; code requires web evidence for retained area claims. |
| Search was unavailable in offline inference and hit a quota error on the hybrid project's backend. | Search before a trip through controlled server functions, save the result, and use local hybrid inference or rules later. |
| On-device models have smaller contexts and do not run in the background. | Send selected facts in short prompts; use code and OS mechanisms for alerts and location updates. |
| Apple's Firebase API names differ from Android and web. | Map a common job policy to `hybridModel`, `systemModel` and `geminiModel` on iPhone and `InferenceMode` on other platforms. |
| An AI answer can imply a false safety certainty. | Require source evidence, reject large or discriminatory area labels, have code add the SOS emergency number, and validate family summaries against supplied facts. |

The hidden **AI in Beacon** test screen on iPhone and web shows each job's mode and where recent logged results ran, without storing the questions or answers. On desktop Chrome, we observed local responses and cloud research. Physical-device offline validation remains a next step for iPhone and Android.

The booking reader uses structured fields, including city and hotel, so cloud research only needs the destination. Personal booking details are processed by on-device AI. “How is she?” sends a request through Firestore; while the traveler's app is open and online, their device drafts an update from recent context, encrypts that response using P-256 ECDH and AES-256-GCM, and sends it back to the requesting browser. That reply mechanism is separate from ordinary live SOS updates, which are **not** end-to-end encrypted.

The family browser requests an update; the traveler's open phone drafts and encrypts the reply. It reports where and when she was last seen without declaring a neighborhood safe.

![Family browser showing an active SOS, map and last-seen timestamp](https://raw.githubusercontent.com/DavidFrumgarzts/beacon/main/docs/devpost/screenshots/07-family-live-sos-presentation.png)

The family view shows the active incident and the age of the last reported location. “How is she?” provides a separate private reply.

### What we tested

- On a **Mac with desktop Chrome 158**, Ask Beacon, a structured booking read and a sign photo ran on the downloaded local model; city research ran in the cloud. The SDK reported the inference location.
- In the **iPhone simulator**, the SDK reported on-device answers for Ask Beacon and SOS.
- Android and iOS simulator runs exercised cloud paths.
- A November 30 test run passed **495 web, Android and Cloud Functions tests**.

These tests covered separate parts. The full journey still needs testing on physical phones, including family push alerts, background location, offline routes and on-device AI.

## Challenges we ran into

**Getting real search evidence.** Asking Gemini to return JSON sometimes produced plausible area descriptions without a Search call. We separated discovery from formatting and reject researched reports without supporting web pages. We also avoid describing an area as safe merely because there are no reports.

**Fitting a city on a small model.** On-device models have limited context and cannot perform Google Search. Beacon stores the research and selects the relevant nearby places, area records, phrases and recent exchanges for each question.

**One product across three SDKs.** Web and Android expose inference modes; iPhone uses system, Gemini and hybrid model types. We defined each job's privacy and connectivity requirement first, then mapped it to each platform's API. Our test tools report actual execution rather than assuming that a requested mode succeeded.

**Catching up without misleading the family.** A lost signal means queued updates are not received updates. We preserve the latest position, distinguish transport states and avoid sending a burst of stale location alerts after reconnecting.

## Accomplishments that we're proud of

- A destination researched online can still inform local answers later, with no internet.
- One short SOS note becomes three focused outputs without asking AI to guess emergency numbers, coordinates or message delivery.
- The family can follow an incident in a browser and request a concise update from the traveler's open device.
- Chrome's local and cloud paths run in the live app, with platform-specific setup documented in the repository.

## What we learned

Hybrid AI is a **timing and data-design decision**, not merely a model toggle. The useful question was what the cloud should prepare before a traveler loses service, and which small jobs the device should perform afterward. Clear fallback and alert states matter as much as a fluent AI answer.

## What's next for Beacon

Add an opt-in **Safe Walk arrival check**. The iPhone app, and the web and Android apps while Beacon is open on screen, are already built to alert trusted contacts when a traveler enters a marked area, stops for about five minutes away from their saved address, or is late on a walking route. The new check would ask the traveler to confirm they're OK before a stop or late-route alert. The alert would say what was observed and when, rather than declare an emergency; sending it still requires a connection.

Test every on-device job and the entire SOS handoff on physical iPhones and Android devices in airplane mode; measure response time, reliability and comprehension. Ask travelers, families and safety experts to review action wording, place categories, translations, and the meaning of each alert status. Expand source coverage carefully, then bring the strongest features to each platform.

## Hackathon track details

**Technological implementation.** Firebase AI Logic is used at runtime for local, cloud and hybrid AI jobs. The project demonstrates context selection for small local models, grounded cloud research, structured extraction, per-job inference modes, test tools that show where AI ran, fallback when a model is unavailable, and a separate reliable dispatch path. See [architecture and setup](https://github.com/DavidFrumgarzts/beacon#readme).

**Design.** The incident flow asks for one short note and presents three distinct audiences. Actions appear before explanations; original text remains available while AI rewrites it; family needs no app, just the web page with alerts turned on; Beacon shows whether an alert is waiting or sent, not whether it was seen.

**Potential impact.** The intended audience is a traveler in an unfamiliar place, plus the trusted person trying to help from home. The UK Foreign Office reported [17,058 British nationals receiving serious consular help abroad in 2014–15](https://www.gov.uk/government/news/17000-british-nationals-abroad-supported-by-foreign-office-last-year). Beacon addresses a specific part of that broader need: access to prepared information and clearer communication when connectivity is unreliable.

**Quality of the idea.** Cloud research prepares a local safety context before an incident; the device uses it under connectivity and privacy constraints; a second local model can help the family interpret an update. The split follows the actual task and the moment it occurs.

**Limits.** Supported on-device hardware and a ready model are required for offline AI; saved facts and prepared phrases remain available without one. Beacon sends no text messages. Family alerts, live updates and “How is she?” need internet; “How is she?” also needs the traveler app open. On the web, automatic alerts work only while the page is open; on Android, only while Beacon is open on screen. New walking routes can work offline only where Beacon has saved the streets. Venue and area data can be stale or incomplete. Live SOS updates are not end-to-end encrypted, and anyone with the full family link can see saved updates. A device-first task may use cloud AI, so the traveler should not assume every prompt or photo remains on the device.

## Built with

Firebase AI Logic, Gemini, Gemini Nano, Apple Foundation Models, Firebase Authentication, App Check, Cloud Functions, Cloud Firestore, Cloud Messaging, Firebase Hosting, Google Search, Google Identity Services and Gmail API, SwiftUI, ActivityKit, MapKit, CryptoKit, Kotlin, Jetpack Compose, JavaScript, Leaflet, OpenStreetMap.

## Try it out

- **Live web app:** https://homeward-6999c.web.app
- **Public repository and platform setup:** https://github.com/DavidFrumgarzts/beacon
- **Demo video:** https://www.youtube.com/watch?v=NP3bX4Re6x0

For the clearest local/cloud comparison, open https://homeward-6999c.web.app/live/?showAi in desktop Chrome and follow the repository's [test steps](https://github.com/DavidFrumgarzts/beacon#for-judges-see-hybrid-ai-in-action). When **More > AI in Beacon** says the model is ready, keep the page open, turn off Wi-Fi, ask a safety question and check the new entry there. Live-search answers aren't listed. On iPhone and Android, follow the repository's setup and App Check instructions; local inference requires a supported physical device. The source repository contains the license, tests and detailed build guides.

**Team:** David Frumgarzts, Alwis Lim and Julia. Built during the November 2026 hackathon.
