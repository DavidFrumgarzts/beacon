# features/stay/
The place she is staying (her home or her hotel), typed in onboarding on "Where are you staying?" (`onboarding/StayStep.kt`).
- `StayPlace.kt`: PURE LOGIC. The saved place (name as typed, latitude, longitude, country code, saved time), reading the map search's answer, and the line shown for each result. Tested in `StayPlaceTest`.
- `StayFinder.kt`: finds the address on OpenStreetMap (Nominatim, `device/MapSearch.kt`; needs a connection once) and saves it.
- `StayStore.kt`: keeps it on the phone (`stay_place.json`).

What the app does with it today: Home's street map (`safetymap/SafetyMapView.kt`) shows it as a small blue home pin (`safetymap/HomePin.kt`). The house on Home's bar shows the walk there, and a stop within 100 m of it sends no automatic alert (`watch/`). There is no hospital check and no email or booking reader on Android.
- `StaySuggest.kt`: pure logic. The addresses suggested while she types, from Photon (photon.komoot.io), after a pause in typing. What she typed and her position rounded to about a kilometre are sent. Nominatim is asked only when she taps Save. Tested in `StaySuggestTest`.
- Home's house and More open the same screen (`onboarding/StayStep.kt`) to add or change the address; the old one stays until a new one is saved.
