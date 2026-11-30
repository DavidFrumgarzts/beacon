# Beacon for iPhone

The traveler app for iOS, in SwiftUI. Same product, data and behaviour as the Android app; the UI is native.
Start with `Beacon/README.md` for the folder map.

## How it uses Firebase AI Logic

Hybrid inference, through the Firebase Apple SDK (Swift Package Manager only):

| Job | Where it runs | File |
|---|---|---|
| Write the SOS sentence from her words | On the iPhone (Apple's Foundation Models, with Apple Intelligence), Gemini in the cloud as fallback | `Beacon/Features/Sos/SosMessageWriter.swift` |
| Ask Beacon: answer from the saved pack | On the iPhone, cloud as fallback; plain rules when no AI can answer | `Beacon/Features/Ask/AskBeacon.swift` |
| Scams travelers report in this city | Cloud only (`AiFeatures.cityScams`), once a day while online, saved for offline; marked "not checked" | `Beacon/Services/CityScamStore.swift` |
| Scam check from a photo | Cloud only (`AiFeatures.scan`): the Firebase SDK can't give photos to Apple's model, so they go to Gemini. With no answer, she says what she sees and saved rules check it on the phone | `Beacon/Features/Scan/ScanPhoto.swift` |
| Research a city for a pack | Cloud only, with Google Search (wired, not used on a screen yet) | `Beacon/AI/AiModels.swift` |
| The note on a Safe Walk ("Take Rua do Lavradio, then…"), when **More > Safe walk** uses Beacon's own router | Only on the iPhone (her route never goes to a cloud model); the plain street list when no model answers | `Beacon/Features/City/WalkNote.swift` |
| Areas to avoid in any city | The `researchAreas` Cloud Function (server AI, quoted sources), saved per city for 14 days; police-data red zones are plain arithmetic, no AI | `Beacon/Services/City/` |
| Zones, place picker, messages, state machine | No AI: plain logic, offline | `Beacon/Logic/` |

Each feature has a fixed mode (`Beacon/AI/AiFeatures.swift`, the same map as the web app): on the iPhone first, on the iPhone only, or cloud only. The "AI in Beacon" screen (More > AI in Beacon) lists them with the reason, says whether Apple Intelligence can run on this iPhone, and shows the last 20 answers and where each ran (no question or answer text is kept).

Ask Beacon's AI and saved-rule answers show where they came from: "On device", "Cloud" or "No AI: saved answer". The SOS message, photo checks and Safe Walk note have similar badges. All models are created in `Beacon/AI/AiModels.swift`.

## Build, test, run (Xcode 27.2, an iPhone 17 simulator)

From the repo root:

```bash
xcodebuild build -project ios/Beacon.xcodeproj -scheme Beacon -configuration Debug -derivedDataPath ios/build -destination 'platform=iOS Simulator,name=iPhone 17'
```

```bash
xcodebuild test -project ios/Beacon.xcodeproj -scheme Beacon -derivedDataPath ios/build -destination 'platform=iOS Simulator,name=iPhone 17'
```

```bash
xcrun simctl boot "iPhone 17"; open -a Simulator
```

```bash
xcrun simctl install booted ios/build/Build/Products/Debug-iphonesimulator/Beacon.app
```

```bash
xcrun simctl location booted set -22.9095,-43.18421
```

```bash
xcrun simctl launch booted app.homeward
```

- Add `-resetBeacon YES` to the launch command to start again from the opening story, or `-demoSetup YES` to skip setup with a made-up traveler and three made-up contacts (debug builds only).
- Add `-openScan YES` to open the scam photo check straight away, and `-scanSays "a man offering cambio, better rate than the banks"` to check those words at once (debug builds only).
- To replay the recorded walk in Lapa (`docs/demo/lapa-walk.csv`) as the phone's position:

```bash
tail -n +2 docs/demo/lapa-walk.csv | xcrun simctl location booted start --speed=4 --interval=2 -
```

  (Give the waypoints on stdin as above. Passed as arguments they start with a minus sign and are silently ignored.)
- To see what the server said to each Firestore write (accepted or refused, and which document), and the debug read-back that proves the family link has data:

```bash
xcrun simctl spawn booted log stream --info --predicate 'subsystem == "app.homeward"'
```

- The first build downloads the Firebase packages (a few minutes). `ios/build/` is build output and is git-ignored.
- Or open `ios/Beacon.xcodeproj` in Xcode and press Run.

## Before AI works: Firebase config and App Check

1. `Beacon/GoogleService-Info.plist` must be on disk (Firebase console > Project settings > the iOS app, bundle id `app.homeward`). It is git-ignored.
   For cloud AI answers, `Beacon/BeaconAI-Info.plist` must be on disk too: the same kind of file from the AI project (the separate Firebase project Beacon uses for hybrid AI), with the keys `API_KEY`, `GOOGLE_APP_ID`, `GCM_SENDER_ID`, `PROJECT_ID` and `BUNDLE_ID`. It is git-ignored. Without it, answers come from the iPhone's own model or the saved rules.
2. App Check is enforced for AI Logic in the project, so every cloud AI call is refused until this app's debug token is registered. Run the app once and look in the Xcode console (or `xcrun simctl spawn booted log stream --predicate 'process == "Beacon"' | grep "debug token"`) for:
   `Firebase App Check debug token: XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX`
   Paste that value into Firebase console > App Check > Apps > the iOS app's menu > Manage debug tokens. The token is a secret: don't commit or share it.
3. Until then Ask Beacon answers from its saved rules ("No AI: saved answer") and the SOS uses the plain sentence. That is the designed fallback, not an error.
4. Release builds use App Attest instead of the debug provider; the app must be registered for App Attest in the console first.

## On a real iPhone (free Apple ID)

1. Open `ios/Beacon.xcodeproj`, select the Beacon target > Signing & Capabilities, tick "Automatically manage signing" and choose your personal team.
2. Plug in the iPhone, pick it as the run destination, press Run, and trust the developer profile on the phone (Settings > General > VPN & Device Management).
3. A free Apple ID signs an app for 7 days and cannot use TestFlight. TestFlight, and App Attest for release builds, need the paid Apple Developer Program.
4. If Xcode says the bundle id `app.homeward` is not available for your team, the id is registered to someone else's team; use that team, or change the id here and add a matching iOS app in the Firebase console.

**Safe demo.** A debug build on a phone starts in test mode, so it can't text your family or call the police by accident:
- Messages never opens. The screen shows "Test mode: no real texts." and the text that would have gone out (SOS, I'm OK, and the "it's over" text).
- "Police 190", "Call police" and "Call ambulance" don't dial. An alert shows "Test mode: would call 190" instead.
- To try the real Messages sheet and dialer on purpose, add the launch argument `-realTexts YES` (Product > Scheme > Edit Scheme > Run > Arguments) and run again. Remove it to go back to test mode. Release builds have no test mode.
- `-demoSetup YES` fills in three made-up contacts with US numbers +1 202-555-0101, -0102 and -0103. The 555-0100 to 555-0199 range is reserved for fiction, so these numbers belong to no one.
- Firestore writes are the same in test mode: with `GoogleService-Info.plist` present, an SOS still writes the trip, incident and updates to the team's Firebase project. Without the file nothing is written.

## What is built

This section describes the first version. The app now also has family check-ins, areas to avoid in any city, Safe Walk, the hotel check, scam checks, AI in Beacon and Live Activities. See the [main README](../README.md) for the current list.

- Setup: the two-part story on the drawn Lapa map, welcome, contacts (her name, how to refer to her, the iOS contact picker, typed numbers), location permission, "get ready" with the bundled Rio pack and an honest line about Apple Intelligence on this device.
- Home: Apple Maps with the pack's zones and places drawn on it, the red-zone alert and buzz, the nearest open place to get help, I'm OK, Police, Hold for SOS (1.5 second hold with a visible fill; VoiceOver double tap).
- Ask Beacon: chat answered from the pack, with the inference badge.
- SOS: describe (type, dictate with the keyboard, five quick picks), editable text with its badge, Send. Send opens Messages with every contact and the text filled in, and at the same moment writes the trip, share, incident and first update to Firestore with the family link in the text. While the SOS is on, location updates go to Firestore under the same rules as Android (200 m or 5 minutes, at most one every 2 minutes, one catch-up update after a gap with no connection). The active screen says honestly what happened on each path.
- The same pure logic as Android, checked by the nine shared vector files in `shared/test-vectors/`.

## What is not built yet, and limits to know about

- **An iPhone app cannot send a text by itself.** She presses send in Messages. iOS never tells an app that a text was delivered, so the screen says "Sent to …" at most, never "… knows".
- **The simulator cannot open Messages.** Debug builds show "Test mode: Messages is not available in the simulator" with the text instead (on a phone, "Test mode: no real texts."; see Safe demo above).
- **The simulator isn't proof for a real iPhone.** On Nov 29, on an Apple silicon Mac, the hybrid model answered two Ask Beacon questions with the Mac's Apple model, and the SDK reported them as on-device. An earlier check saw the simulator refuse Apple's model, so results can vary. iPhone-only jobs use plain fallbacks on the simulator when they check whether the model is ready. Testing on-device AI properly needs a real iPhone with Apple Intelligence.
- **Location is "While Using the App" only.** Updates go out while Beacon is on screen during an SOS; background updates are a later phase. Live Activities show the last state Beacon set; only their timers keep moving while iOS has Beacon suspended.
- Built, but not yet checked on a real iPhone: Live Activities and the Dynamic Island, widgets, the Control Center control and app shortcuts. Opening `beacon://sos` never starts an SOS; she still holds the button.
- Not built yet: listening and safety checks, home base, safe phrase, pack download by pairing code, building a pack on the phone (the cloud research model is wired but no screen calls it).
- The pack is the one bundled from `shared/fixtures/rio-lapa-pack.json`.
- Minimum iOS 18.1. Swift 6 language mode. Firebase Apple SDK 12.19.3 (12.13.0 or later is required for hybrid inference).

## First simulator check (Nov 24; some details have since changed), and what still needs a real iPhone

Checked on an iPhone 17 simulator: the whole setup, Home with the Lapa zones and places, Ask Beacon (answered by the saved rules, because the cloud call is refused until the App Check debug token is registered), Hold for SOS, the compose screen, Send in test mode, the active screen, a location update two minutes later on the recorded walk, and ending the SOS. The real Firestore project accepted the trip, the share, the incident and the updates, in that order, and a read-back from the server showed `updates [alert, update, ended]` and `phase Resolved`.

Still needs a real iPhone (simulator results for Apple's model vary; see above): on-device AI and the "On device" badge, the Messages sheet and pressing send, the phone dialer, the hold gesture's haptic, VoiceOver, App Attest, and what the map shows with no connection at all.
