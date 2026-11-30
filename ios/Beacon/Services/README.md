# Services/
The phone, the network and Firebase. Screens reach these through `App/AppServices.swift`, never directly.
- `Stores.swift`: her profile, contacts and setup choices, saved on the phone. `PackStore.swift`: the safety pack (the bundled Lapa pack until another is saved).
- `LocationService.swift`: GPS, read only while Home is open or an SOS is on. `NetworkMonitor.swift`: is there a connection? `Clock.swift`: now, and the "1:56 AM" format.
- `FirebaseSetup.swift`: App Check (debug provider in debug builds), anonymous sign-in, Firestore offline storage.
- `IncidentSync.swift`: writes trip, share, incident and updates to Firestore (shape: `shared/schema/README.md`) and says whether they have synced. `IncidentRecord.swift`: the incident document's fields. `SyncLog.swift`: logs what the server said to each write (accepted or refused).
- `IncidentSync+FamilyLink.swift`: makes her trip and family link before any SOS (trips + shares, like the web app), and "turn off their link". The link carries the trip's link key after `#k=`.
- `FamilyAnswering.swift`: "How is she?" Her phone answers trusted people by itself while Beacon is open (on-device AI only, or the plain words), locked for the asker; saves her latest update (locked with the link key) every 5 minutes, 2 when moving; keeps her trail (24 h, this phone only); pause; the log of answers.
- `FamilyAlerts.swift`: push alerts to family through the `alertFamily` Cloud Function (SOS, walked into an area marked dangerous, stopped 5 minutes on the way back). Queued with no signal, sent when it's back, logged. Test mode logs "Test mode: not sent" and sends nothing. `FamilyServices.swift` wires both to GPS, the network and the SOS.
- `IncidentEngine.swift`: owns the incident; feeds events to the reducer. `IncidentEngine+Effects.swift`: does what the reducer asks (location, AI rewrite, Messages, Firestore).
- `BookingCheck.swift`: a booking -> the hotel on the map, hospitals around it and the drive to the nearest one (Apple MapKit, free), saved as her trip (UserDefaults `beacon.booking`, phone only).
- `City/CityService.swift`: Any city: her city, places, researched areas (every 14 days, partial answers again in an hour), police red zones (per 2 km square, a week), the safe walk. Saved with the web app's keys. `City/CityFetch.swift`: Nominatim, Overpass, the police feeds, and the `researchAreas` Cloud Function (FirebaseFunctions).
- `CityScamStore.swift`: which city you're in (Apple's geocoder, saved) and its scams: the pack's own plus what the cloud model adds once a day, saved for offline.
