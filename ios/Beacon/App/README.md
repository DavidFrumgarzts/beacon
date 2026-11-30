# App/
Starts the app and holds shared objects.
- `BeaconApp.swift`: the entry point. Starts the services once and hands them to the screens.
- `AppServices.swift`: creates every shared object (stores, GPS, Firestore sync, the incident engine). Look here to see where anything comes from. Also the debug launch options (`-resetBeacon YES`, `-demoSetup YES`).
- `TestMode.swift`: test mode, only in the simulator: no alerts or calls. On a real iPhone everything is real.
- `DebugRedArea.swift`: debug builds only, off unless turned on: a red area the user marked in New Haven.
- `RootView.swift`: setup on first launch, then Home; the SOS screens cover everything while an SOS is on.
