# Features/Home/
Home is the map, edge to edge, with one bar on top and one at the bottom (the same layout as the website's Home, `web/live/js/app.js` `home`).
- `HomeScreen.swift`: puts the pieces together and handles taps; reads location only while Home is open.
- `HomeMap.swift`: Apple Maps with the pack's zones, places and your dot drawn on top by Beacon. While you navigate, it follows you close in and turns the way you face.
- `HomeTop.swift`: the "Ask Beacon anything" bar, and the line under it until Beacon knows where you are.
- `HomeBar.swift`: the dark bar at the bottom (Help, People, SOS, Home, More) and the round hold-for-SOS button. While you navigate: the distance and minutes left, SOS and End.
- `GuideViews.swift`: what else shows while you navigate: the walk's warnings, "You're off the blue line" and the like, and Recenter. Its rules are in `Logic/City/WalkGuide.swift`.
- `HomeDrawers.swift`: the cards that open just over the bar: Help near you (nearest open place, I'm OK, Police), More (Safe walk, hotel, Scams here, who gets your SOS; AI in Beacon only with `-showAi YES`), and the card for a place shown on the map. What More lists is decided in `Logic/HomeMenu.swift`.
- `RedZoneBanner.swift`: the alert under the Ask bar when a red zone is close at a risky hour.
- `CityLookMap.swift`: Home while she looks at another city she asked Ask Beacon about: the map on that city with its areas to avoid in red (tap one for why), and the card with "Back to you".
