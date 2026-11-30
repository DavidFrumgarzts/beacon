# features/home/
Home is the map, calm like a maps app (the same design as the website's Home): the map fills the screen, one Ask bar on top, one bar at the bottom. One file per piece:
- `HomeScreen.kt`: puts the pieces together and handles taps. Shows the illustrated map (`lapamap/`) inside Lapa, the real street map (`safetymap/`) anywhere else. What the map is showing because she asked (another city's areas from `cityareas/`, a walk from `walkroute/`, a place to get help) has its card just above the bottom bar. The place she is staying (`stay/`) is a small home pin on the real street map (not on the drawn Lapa map).
- `HomeTopBar.kt`: the "Ask Beacon anything" bar, and the quiet line under it while Beacon doesn't know where she is.
- `RedZoneBanner.kt`: alert under the Ask bar when a red zone is close at night.
- `HomeBar.kt`: the dark bottom bar: Help, People (who gets the SOS), the round hold-for-SOS button (or "SOS is on" while one runs), Scan, More.
- `HomeDrawers.kt`: the card that opens over the bar. Help near you: nearest open place to get help, I'm OK, Police (far from the saved pack's city these come from `nearhelp/`: real places around her or a plain "none yet", and her country's number). More: the ambulance call, the embassy call and local phrases from the pack, and the "add my location to I'm OK" switch.
- `HomeText.kt`: pure logic. Which drawer is open after a tap, and the short lines Home shows. Tested in `HomeTextTest`.
- `NearbyFeed.kt`: pure logic. Closest risky zone (status by hour) + nearest open safe place, and the `clock()` / `distance()` / `placeDistance()` text helpers.
