# features/cityareas/
Another city's areas to avoid at night, for checking a place before booking a hotel there. Ask Beacon: "Show me the dangerous areas in Lisbon" → the answer → "Show Lisbon on the map" → Home with the map on Lisbon, its areas in red, and "Back to you". Same behaviour and wording as the website.
- `CityAreas.kt`: PURE LOGIC, no AI. Which city a question names (`cityAsked`), reading the map search and the server's answer, the 20 km filter (`near`), tiny shapes made big enough to see (`seen`), and every sentence shown. Tested in `CityAreasTest`.
- `CityAreaLookup.kt`: the two network calls: the city on OpenStreetMap (Nominatim), then the `researchAreas` Firebase function (default project, us-central1, up to 200 s). Returns null when it can't run, and Ask Beacon answers as usual.
- `CityLookCard.kt`: the card on Home: "Lisbon: 4 areas to avoid at night" and "Back to you"; and what a tap on a red area shows (its name and why; the sites open when she taps "Reported online").

Rule: areas come only from the server's answer. Nothing is saved on the phone; the lookup is kept while the app is open.
