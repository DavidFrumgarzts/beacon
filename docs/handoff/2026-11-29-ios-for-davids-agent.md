# For David's agent: what the iPhone app needs from you (2026-11-29)

The demo video leads with the iPhone app, because only a native app can show the hybrid model answering
**on the device** on a phone (Safari on iPhone has no built-in model, so the web app always uses the cloud there).
Alwis is bringing every web feature to iOS. This file lists what only someone with access to the Firebase
projects can do. Tick each box, and send anything secret privately (see the rules below).

Rules that still hold:
- No new paid services, APIs, quotas or plans.
- Never commit, paste into a PR, issue or public chat: plists, API keys, App Check debug tokens.
- Registering debug tokens and adding app registrations in our two existing projects is fine.

## What's on `main` for iOS now

| Feature | State | Main files |
|---|---|---|
| Family & alerts: family link with `#k=`, "How is she?" answers (on-device model only), saved updates every 5 min, automatic SOS / danger / stopped alerts | merged | `ios/Beacon/Features/Family/`, `Services/FamilyAnswering.swift`, `Services/FamilyAlerts.swift`, `Logic/FamilyAnswers.swift`, `Logic/Seal.swift` |
| AI in Beacon screen (where each answer ran, last 20) and scams in your city | merged | `ios/Beacon/Features/AiInBeacon/`, `Features/CityScams/`, `AI/AiLog.swift`, `AI/AiFeatures.swift`, `Logic/CityScams.swift` |
| Any city (areas, police red zones, safe walk), booking & trip, scam photo check, Dynamic Island / Live Activity / widgets | in progress on branches, merged when done | |

None of the merged iOS work has run against real Firebase yet, because Alwis's checkout has no iOS plists.

## 1. Nothing new on the server

Checked against `backend/`; no deploy is needed for iOS:
- iOS writes the same Firestore paths as the web: `trips/{id}`, `trips/{id}/incidents/{id}/updates/{id}`,
  `trips/{id}/latest/now`, `trips/{id}/checkins/{id}`, `shares/{id}`.
- iOS calls the existing `alertFamily` callable (region `us-central1`) with `{ kind, tripId, ...fields }`.
  Kinds are `sos`, `danger` and `still`, which `texts.js` accepts.
- Cloud AI goes through Firebase AI Logic in `beacon-ai-0c8389`, as a second Firebase app named `beacon-ai`.

- [ ] Please sanity-check one thing we couldn't run: that the iOS writers produce fields the rules accept
      (`validTrip`, `validIncident`, `validUpdate`, and the `latest` / `checkins` rules in
      `backend/firebase/firestore.rules`). The writers are `ios/Beacon/Services/IncidentSync.swift`,
      `IncidentSync+FamilyLink.swift` and `FamilyAnswering.swift`. Write down any field that doesn't match.

## 2. The two iOS config files (send privately, never commit)

Both are git-ignored. Without them the app runs with Firebase off: no family link, no cloud AI.
- [ ] `ios/Beacon/GoogleService-Info.plist`: the iOS app in `homeward-6999c`.
- [ ] `ios/Beacon/BeaconAI-Info.plist`: the iOS app in `beacon-ai-0c8389`. It is read with
      `FirebaseOptions(contentsOfFile:)`, so it's a normal `GoogleService-Info.plist` from that project, renamed.
- [ ] Bundle id: the project uses `app.homeward` and has no development team set. Alwis signs with a
      **free** Apple ID, which can't use `app.homeward` if that id is registered to your Apple team. If it is,
      register a second iOS app with bundle id `app.homeward.alwis` in **both** projects, and send those
      two plists instead. If either project's iOS API key is restricted to iOS apps, add that bundle id too.

## 3. App Check on iOS (both projects)

Debug builds use `AppCheckDebugProviderFactory` for **both** Firebase apps (`Services/FirebaseSetup.swift`).
`alertFamily` has `enforceAppCheck: true`, and AI Logic checks App Check too, so an unregistered token
means every alert and every cloud answer is refused.
- [ ] Register the existing "Alwis localhost" debug token (the one already on the web apps) on the iOS app
      in `homeward-6999c` **and** in `beacon-ai-0c8389`. Alwis sets it in Xcode as the scheme environment
      variable `FIRAAppCheckDebugToken`, so the simulator and the iPhone use one known token.
- Release builds use App Attest. That isn't needed for the demo and hasn't been tried with a free team.

## 4. Facts still needed (reply in the PR or privately, never paste keys)

- [ ] Which Google Cloud project owns the billed `GEMINI_KEY` used by `researchAreas`? If it's
      `beacon-ai-0c8389`, the "no billing account" comments in `ios/Beacon/Services/FirebaseSetup.swift`,
      `web/ai-config.js` and the README are wrong and we'll fix them.
- [ ] The current Remote Config `cloud_model` in `beacon-ai-0c8389`.
- [ ] Have you seen Apple's model answer **on device** on any iPhone, or Gemini Nano on any Android phone?
      Which device and feature? We only claim what we've seen.
- [ ] A working family link from a test trip, if you have one, for filming.

## 5. Please keep these web contracts stable (iOS copies them)

iOS ports these files exactly, and one iOS test reads `web/js/ai.js` to compare. If you change one, say so
in your PR so the iPhone can follow:
- `web/js/ai.js` `FEATURES` (feature keys, modes, names, reasons) and the `beacon.ailog` log format.
- `web/js/seal.js` (ECDH P-256 + AES-GCM, base64 and JSON layout).
- `web/js/checkin.js` (answers, trail, saved update) and `web/js/alerts.js`.
- `web/js/cityscams.js` (prompt and parsing) and `backend/functions/texts.js` (alert kinds and fields).

## 6. Your recent web changes we're bringing to the iPhone

So you don't have to do them twice, Alwis's side is porting:
- Hold for SOS sends the alert by itself. On iOS the text still goes through the Messages sheet, because
  an app can't send texts silently; the family push goes out by itself through `alertFamily`.
- Onboarding gives the Beacon Family link once someone is added.
- Ask Beacon knows the areas to avoid and gives general safety advice instead of "I don't have that saved".
- Researched areas (`web/js/areas.js`) and places de-duplication.
