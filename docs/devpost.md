# Beacon: text for the Devpost page

Draft for Julia to edit. Everything here is true of the code on `main` today; the lines marked TODO need a person.

## The one line

Safety help that still works when your signal doesn't.

Beacon gets your phone ready while you have Wi-Fi, so it keeps you safe when you don't.

## Why hybrid is the product

- Help is needed most where the signal is worst: a back street, a station, an ATM at night. So the everyday answers run on the device.
- Private things, like her location and her emails, never go to a cloud model. Those features run on the device only.
- The cloud is used only for what needs a big model: researching a city while you're online. The result is saved for offline.

## Who it's for

Travelers, and the people at home who worry about them.

## The problem

An American tourist was walking back from a bar in Rio at night. His map took the quickest way, into a dangerous area, and never warned him. Trouble abroad tends to come where the signal is weakest: a back street, a station, an ATM at night. That is exactly when a cloud assistant can't answer.

In one year the UK Foreign Office gave serious consular help to 17,058 British travelers abroad ([gov.uk, 2014/15](https://www.gov.uk/government/news/17000-british-nationals-abroad-supported-by-foreign-office-last-year)).

TODO (David): one line from a real tester, quoted with permission.

## What it does

- **Gets a city ready while you're online.** Hospitals, police, the scams travelers report there, and the areas to avoid at night, saved on the phone.
- **Ask Beacon, with no signal.** Answers from the saved facts, on the device's own model.
- **Scam check from a photo.** Point the camera at an ATM, a taxi offer or a ticket seller; the verdict comes on the device when it can.
- **SOS.** One press writes a clear message for the people you trust, with where you are.
- **"How is she?"** Family can ask any time. Beacon answers by itself, locked so only they can read it. Her location is never sent to a cloud model.
- **A hotel check.** Beacon reads your booking and finds the nearest hospital and the drive there.

## How it uses Firebase AI Logic (hybrid inference)

Every AI answer goes through Firebase AI Logic's hybrid API. One rule decides the mode: on the device by default, on the device only when it's private, in the cloud only when the task needs a big model.

| Feature | Mode | Why |
|---|---|---|
| Ask Beacon | `PREFER_ON_DEVICE` | Must work with no signal; the cloud helps when the device has no model |
| SOS message rewrite | `PREFER_ON_DEVICE` | Seconds matter and the signal may be gone |
| Scam photo check | `PREFER_ON_DEVICE`, with the photo | Works at the ATM with no data |
| Check-in answer ("How is she?") | `ONLY_ON_DEVICE` | Her location never goes to a cloud model |
| Booking reader (your emails) | `ONLY_ON_DEVICE`, JSON schema | Emails stay on the device |
| Booking reader (sample) | `PREFER_ON_DEVICE`, JSON schema | Made-up text, so the cloud may help |
| Family summary | `ONLY_ON_DEVICE` | Her location and updates stay on the family's computer |
| Scams reported in a city | `ONLY_IN_CLOUD` | Needs a big model's knowledge; done once online, saved for offline |
| Areas to avoid in a city | Server (`researchAreas` Cloud Function) | Gemini with Google Search reads several web sources; saved for offline |

- The badge under each answer ("On this computer" / "Cloud") is read from the SDK's `inferenceSource`. It is never guessed.
- Chrome's built-in model starts from a tap (`initializeDeviceModel()`), with download progress shown.
- On-device does more than text: the scam check sends a photo, and the booking reader gets JSON held to a schema.
- Private features make no model call at all when the device has no model; plain rules answer.
- The "AI in Beacon" screen lists the last answers, where each ran and why.
- Three platforms, one setup: Web (Gemini Nano in Chrome), Android (Gemini Nano through AICore, `OnDeviceConfig(PREFER_ON_DEVICE)`), iOS (Apple Foundation Models, `hybridModel`).
- What the cloud costs: the hybrid model's cloud side uses the Gemini Developer API's free tier, in a separate Firebase project used only for AI. One part is paid: researching the areas to avoid in a city uses Gemini with Google Search grounding, capped at 20 cities a day in the `researchAreas` Cloud Function.

Diagram: `docs/hybrid-split.svg`.

## Google and Firebase APIs used

- **Firebase AI Logic, hybrid inference**, on all three platforms:
  - Web: `getGenerativeModel` with `mode` set per feature to `PREFER_ON_DEVICE`, `ONLY_ON_DEVICE` or `ONLY_IN_CLOUD` (`web/js/ai.js`).
  - Android: `OnDeviceConfig(mode = PREFER_ON_DEVICE)`, Gemini Nano through AICore (`AiModels.kt`).
  - iOS: `hybridModel(primary: .systemModel(), secondary: .geminiModel(...))`, Apple Foundation Models (`AiModels.swift`).
- **Gemini 3.5 Flash-Lite**: the cloud side of the hybrid model, through the **Gemini Developer API**.
- **Gemini 3.8 Flash with Google Search grounding**: researches the areas to avoid in a city (`researchAreas` Cloud Function). Paid, capped at 20 cities a day.
- **Chrome Prompt API** (Gemini Nano in Chrome): the on-device side on the web.
- **Vertex AI Gemini API**: city research with Google Search on Android and iOS.
- **App Check** with **reCAPTCHA Enterprise** on the web (debug provider in phone debug builds).
- **Remote Config**: `cloud_model` picks the cloud model on the web without a release.
- **Firebase Authentication** (anonymous sign-in), **Cloud Firestore**, **Cloud Functions**, **Firebase Cloud Messaging** (family alerts), **Firebase Hosting**.
- **Gmail API** with **Google Identity Services** (`gmail.readonly`): finds hotel booking emails. The booking reader runs on the device only.
- **Google Maps directions links**: the drive from the hotel to the hospital, and maps in SOS messages.

## How to test it

1. Open https://homeward-6999c.web.app in desktop Chrome 139 or later. No sign-up. Ask Beacon something. The answer is marked **Cloud**.
2. In `chrome://flags`, enable `#prompt-api-for-gemini-nano-multimodal-input` and `#prompt-api-for-gemini-nano`. Restart Chrome. (The model needs about 22 GB of free disk.)
3. Open Beacon and tap anywhere. A line at the bottom shows the model downloading.
4. Ask again. The answer is marked **On this computer**.
5. Turn Wi-Fi off and ask once more. It still answers.
6. Open Edit > AI in Beacon to see where each answer ran, and why.

Phones (build from the repo, steps in the README):

- **Android:** answers on the device on a phone with Gemini Nano (Pixel 9 or newer, recent Samsung flagships). The emulator has no Gemini Nano, so it shows cloud answers.
- **iOS:** answers on the device on an iPhone with Apple Intelligence. The simulator can't run Apple's model, so it always falls back to the cloud.

## What we've seen working, and what we haven't

- Seen on real hardware: desktop Chrome 158 on a Mac. Ask Beacon, the booking reader and a photo were answered on the computer; city research by the cloud.
- Seen on an emulator: the Android app answering Ask Beacon from the cloud, with the "Cloud" badge.
- TODO (Alwis): an Android phone with Gemini Nano answering in airplane mode. Until then, say plainly that Android's on-device path is in the code but not yet seen on a device.
- TODO (today): seen on a real iPhone 18 Pro in airplane mode, answering on the device. Fill in once filmed.

## What's next

- Alerts to family on WhatsApp (today: push alerts and text messages).
- Location updates while the app is in the background.
- The web's newer features (hotel check, saved updates, safe routes in any city) on Android and iOS.

## Built with

Firebase AI Logic (hybrid inference), Gemini Nano in Chrome, Gemini Nano on Android (AICore), Apple Foundation Models, Gemini 3.5 Flash-Lite, Gemini 3.8 Flash with Google Search, Firebase Hosting, Firestore, Cloud Functions, App Check, Remote Config, Cloud Messaging, Gmail API, Kotlin and Jetpack Compose, SwiftUI, plain JavaScript, OpenStreetMap.

## Submission checklist

- [ ] Video on YouTube: 3 minutes or less, public, in English.
- [ ] Repo public, with Apache-2.0 shown in the About box.
- [ ] Live URL: https://homeward-6999c.web.app
- [ ] Cover image, 5–6 screenshots, and `docs/hybrid-split.svg`.
- [ ] TODO (David): one real tester quote, with permission.
