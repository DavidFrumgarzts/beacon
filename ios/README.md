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

Each feature has a fixed mode (`Beacon/AI/AiFeatures.swift`, the same map as the web app): on the iPhone first, on the iPhone only, or cloud only. The "AI in Beacon" screen is for debugging. It's only in debug builds launched with `-showAi YES` (then More > AI in Beacon). It lists them with the reason, says whether Apple Intelligence can run on this iPhone, and shows the last 20 answers and where each ran (no question or answer text is kept).

The main screens don't say where an answer came from. `AiLog` records it for the debug screen. All models are created in `Beacon/AI/AiModels.swift`.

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
- To replay the recorded walk in Lapa (`docs/demo/lapa-walk-iphone.csv`) as the phone's position:

```bash
tail -n +2 docs/demo/lapa-walk-iphone.csv | xcrun simctl location booted start --speed=4 --interval=2 -
```

  (Give the waypoints on stdin as above. Passed as arguments they start with a minus sign and are silently ignored.)
- To see what the server said to each Firestore write (accepted or refused, and which document), and the debug read-back that proves the family link has data:

```bash
xcrun simctl spawn booted log stream --info --predicate 'subsystem == "app.homeward"'
```

- The first build downloads the Firebase packages (a few minutes). `ios/build/` is build output and is git-ignored.
- Or open `ios/Beacon.xcodeproj` in Xcode and press Run.

## Before AI works: Firebase config and App Check

To test hybrid AI with your own Firebase project, follow the [iPhone steps in the main README](../README.md#2-iphone-start-here). In short:

1. Put your AI project's iOS config file in `ios/Beacon/`, renamed `BeaconAI-Info.plist`. This is the only config file you need for hybrid AI. Its bundle ID should match your build: `app.homeward` for the simulator, or your own ID for a real iPhone. A separate `GoogleService-Info.plist` turns on family features and live search. Git ignores both files.
2. Run Beacon from Xcode. On the first launch, look for `Beacon App Check debug token` in the Xcode console. Register the token in **Security > App Check > Apps > your app's menu > Manage debug tokens**, then run Beacon again. If you use both config files, register it for both apps. Keep the token secret.
3. Until you do, cloud AI requests are refused. Apple's model can still answer if it's ready. Otherwise, Ask Beacon uses saved rules and SOS uses a pre-written message.
4. Release builds use App Attest instead of the debug provider; the app must be registered for App Attest in the console first.

## On a real iPhone (free Apple ID)

1. Open `ios/Beacon.xcodeproj`, then go to Signing & Capabilities. For both the Beacon and BeaconWidgets targets, tick "Automatically manage signing" and choose your personal team.
2. Plug in the iPhone, pick it as the run destination, press Run, and trust the developer profile on the phone (Settings > General > VPN & Device Management).
3. A free Apple ID signs an app for 7 days and cannot use TestFlight. TestFlight, and App Attest for release builds, need the paid Apple Developer Program.
4. If Xcode says the bundle id `app.homeward` is not available for your team, choose your own ID. Select the Beacon project, open Build Settings and change `BEACON_BUNDLE_ID` for Debug. Register an iOS app with that ID in Firebase, then use its config file. Don't commit the change.

**Safe demo.** A debug build on a phone starts in test mode, so it can't text your family or call the police by accident:
- Messages never opens. The screen shows "Test mode: no real texts." and the text that would have gone out (SOS, I'm OK, and the "it's over" text).
- "Police 190", "Call police" and "Call ambulance" don't dial. An alert shows "Test mode: would call 190" instead.
- To try the real Messages sheet and dialer on purpose, add the launch argument `-realTexts YES` (Product > Scheme > Edit Scheme > Run > Arguments) and run again. The choice is remembered, so it also holds when Beacon is opened from the Home Screen; launch once with `-realTexts NO` to go back to test mode. Add `-noCalls YES` to keep texts and family alerts real but never open the dialer (for filming). Release builds have no test mode.
- `-demoSetup YES` fills in three made-up contacts with US numbers +1 202-555-0101, -0102 and -0103. The 555-0100 to 555-0199 range is reserved for fiction, so these numbers belong to no one.
- Firestore writes are the same in test mode: with `GoogleService-Info.plist` present, an SOS still writes the trip, incident and updates to the team's Firebase project. Without the file nothing is written.

## What is built

This section describes the first version. The app now also has family check-ins, areas to avoid in any city, Safe Walk, the hotel check, scam checks, AI in Beacon and Live Activities. See the [main README](../README.md) for the current list.

- Setup: the two-part story on the drawn Lapa map, welcome, contacts (her name, how to refer to her, the iOS contact picker, typed numbers), location permission, "get ready" with the bundled Rio pack and an honest line about Apple Intelligence on this device.
- Home: Apple Maps with the pack's zones and places drawn on it, the red-zone alert and buzz, the nearest open place to get help, I'm OK, Police, Hold for SOS (1.5 second hold with a visible fill; VoiceOver double tap).
- Ask Beacon: chat answered from the pack.
- SOS: describe (type, dictate with the keyboard, five quick picks), editable text, Send. Send opens Messages with every contact and the text filled in, and at the same moment writes the trip, share, incident and first update to Firestore with the family link in the text. While the SOS is on, location updates go to Firestore under the same rules as Android (200 m or 5 minutes, at most one every 2 minutes, one catch-up update after a gap with no connection). The active screen says honestly what happened on each path.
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

Still needs a real iPhone (simulator results for Apple's model vary; see above): on-device AI, the Messages sheet and pressing send, the phone dialer, the hold gesture's haptic, VoiceOver, App Attest, and what the map shows with no connection at all.
