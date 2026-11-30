# features/watch/
Automatic push alerts to her people, with no tap, by the same rules as the iPhone and the website. No AI. They work only while Beacon is open on the screen, and sending needs internet.
- `FamilyAlertRules.kt`: pure logic. Every red area at any hour (the same name is one area, back within 5 minutes is the same visit), and a stop of 5 minutes, once per stop, except within 100 m of where she's staying. Tested in `FamilyAlertRulesTest`.
- `RouteWatch.kt`: pure logic. A walk not finished in its planned time plus 5 minutes, once she has walked 50 m.
- `FamilyWatch.kt`: pure logic. Puts them together, and keeps what they know across screens and pauses. After Beacon opens again, a good new position comes before "late"; without one for a minute, "late" still goes, unless her time ran out while Beacon was closed. Tested in `FamilyWatchTest`.
- `FamilyWatchLoop.kt`: feeds it GPS every 5 seconds while Beacon is open, also when she stands still.
- `AlertPause.kt`: her "Pause automatic alerts" on the People screen. SOS, "it's over" and "I'm OK" are never paused.

The alerts go out through `sos/sending/FamilyAlerts.kt`, in a group of their own, so one of them can never hold back an SOS. This app has no police-data areas, so there are no alerts about those.
