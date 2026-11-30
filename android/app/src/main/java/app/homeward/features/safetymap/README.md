# features/safetymap/
- `ZoneChecker.kt`: pure logic. Inside a zone? Red zone ahead at this hour? Distance to its nearest edge.
- `ApproachDetector.kt`: pure logic. Buzz only when walking TOWARD a risky red zone, once per zone per 15 min.
- `ZoneWarningWriter.kt`: on-device AI rephrases the saved reasons into one warning.
- `SafetyMapView.kt`: the map with zones drawn. Home uses it full-screen, also for another city's areas to avoid (`cityareas/`) and for walks. It centers once, then is hers to move. In the walking view it follows her and turns the way she faces; the compass only turns the arrow and the map, nothing is drawn again for it.
- `YouPin.kt`: draws her arrow.
- `ZoneLabel.kt`: Citizen-style pill label on the map ("R. dos Inválidos · after 11pm").
- `HomePin.kt`: draws the small blue home pin for the place she is staying (`stay/`).
