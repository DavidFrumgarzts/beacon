# Logic/
Pure logic: no UIKit, no Firebase, no AI. Each file is a port of the Android file named in its header, and
`ios/BeaconTests` runs the shared cases in `shared/test-vectors/` against it, so iOS, Android and web give the same answers.
- `GeoPoint.swift`: lat/lng, distance, the short coordinate text, the map link (always with a dot, whatever the phone's language).
- `SafetyPack.swift`: the saved city pack (numbers, phrases, places, zones). Unknown fields are ignored, missing ones get defaults.
- `RioStreets.swift`: the Rio demo zones and places to get help, moved to where they really are, for the iPhone's real map. Android and `/rio` keep the shapes that match their drawn map.
- `ZoneChecker.swift`: inside a zone? risky at this hour? red zone ahead? `ApproachDetector.swift`: when to buzz.
- `SafePlacePicker.swift`: the nearest open place to get help, with the reason. `NearbyFeed.swift`: "11pm", "250 m".
- `Situation.swift` (what kind of trouble, by key words), `ActionChecklist.swift` (the reviewed steps), `PhrasePicker.swift` (which saved phrase to show a stranger).
- `IncidentMessages.swift`: every text a contact can get. `UserProfile.swift`: her name and how to refer to her. `UpdateThrottle.swift`: when a location update goes out.
- `DeliveryWording.swift`: Android's "sent" wording (kept for the shared vectors). `SosPathWording.swift`: the iOS wording for its two paths, Messages and the live link.
- `AskBeaconPrompt.swift`: the facts handed to the model. `AskBeaconRules.swift`: answers with no AI at all.
- `CheckInMessage.swift`, `PhoneNumber.swift` (also `Names.join`), `TrustedContact.swift`, `LapaMapProjection.swift` (also `Heading`).
- `ScamCheck.swift`: the photo check against the city's saved scams (`CityScams.swift`): the prompt and reading its answer, and the no-AI word match (port of `web/js/scams.js` and `web/js/cityscams.js`).
- `IntroPages.swift`: the four picture screens before setup: words, tints, picture layers and their speeds, what each asks for (port of `web/live/js/intro.js`).
- `StayPage.swift`: "Where are you staying?", the first screen of setup's trip step: its words, picture, the two choices that work on an iPhone (paste a booking, type an address), and what it says while an address is checked or not found (port of `stay()` in `web/live/js/onboard.js`).
- `Incident/`: the contracts and the state machine.
- `Booking.swift`: "Check your hotel": the AI prompt, reading its answer, a plain reading without AI, the hospital warning, and whether the hotel is in an area to avoid. `LocalHelp.swift`: the numbers, embassy, places and areas for where she is, so nothing from the Rio pack shows in another country; Home, SOS, Ask Beacon and family alerts all use it. `EmergencyNumbers.swift`: police and ambulance numbers by country (the phone's country first, then the booking's).
- `City/`: Any city, ported from the web app. `AvoidArea.swift` (areas to avoid, when they apply, which may alert: never police data; their lines for Ask Beacon, web `areaLines`; when to ask researchAreas again), `CrimeData.swift` (NYC, Chicago, San Francisco, Seattle and UK police data URLs and rows), `Hotspots.swift` (150 m cells, at least 5 reports and the top 5%, shown within a 30-minute walk or on the route), `WalkRouter.swift` (her own walking router around the areas), `WalkGuide.swift` (a walk's warnings, and the walking map: what is left, off the line, where it looks), `CityPlaces.swift` (city name, places to get help, one pin per place).
- `FamilyAnswers.swift`: "How is she?" wording, who gets an answer, the trail and saved updates (`web/js/checkin.js`), and when family is alerted by itself (`web/js/alerts.js`).
- `Seal.swift`: the locks family pages open (`web/js/seal.js`, with CryptoKit): ECDH P-256 + AES-GCM 256 for answers, the link key for saved updates. Same JSON and base64 as the web.
- `CityScams.swift`: scams in a city: the model prompt, reading its answer, once-a-day timing, merging, and the wording (port of `web/js/cityscams.js`).
- `AreaLookup.swift`: another city's areas to avoid at night (Ask Beacon, before booking a hotel there): which city a question names, reading the map search's and the `researchAreas` function's answers, small shapes made big enough to see, the 20 km rule, and the wording (port of `cityAsked` in `web/js/arearesearch.js` and `seen` in `web/js/areas.js`).
