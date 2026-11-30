# features/stay/
The place she is staying (her home or her hotel), typed in onboarding on "Where are you staying?" (`onboarding/StayStep.kt`).
- `StayPlace.kt`: PURE LOGIC. The saved place (name as typed, latitude, longitude, country code, saved time), reading the map search's answer, and the line shown for each result. Tested in `StayPlaceTest`.
- `StayFinder.kt`: finds the address on OpenStreetMap (Nominatim, `device/MapSearch.kt`; needs a connection once) and saves it.
- `StayStore.kt`: keeps it on the phone (`stay_place.json`).

What the app does with it today: Home's street map (`safetymap/SafetyMapView.kt`) shows it as a small blue home pin (`safetymap/HomePin.kt`). Nothing else uses it yet: there is no route back to it, no hospital check and no email or booking reader on Android.
