# Onboarding: Rio opening screen (design)

Approved by David on 2026-11-28. Figma file `jCWSWsN9Cf2zJBWWP4n5Pf`, page "Onboarding v3", section "Onboarding v4 · Rio opening (proposal)", frame "01 Rio · one screen" (node 76:2164).

## Why

David wants the first screen to be the problem most travelers will recognize: walking back at night, a regular map sends you the quickest way, into a dangerous area, and never says so. Beacon shows the areas to avoid and routes around them.

## What changes

- Screen 1 (`night`) shows the Rio story instead of the India hospital story, in one screen:
  - Top: "Lapa, Rio de Janeiro · 1:40 a.m."
  - Map picture (exported from Figma at 3x, `web/live/img/onb-rio.png`): the dangerous area in red, his map's grey dotted route through it ("His map · through it"), Beacon's blue route around it ("Beacon · around it").
  - Story: "An American tourist was walking back from a bar in Rio at night. His map took the quickest way, into a dangerous area, and never warned him. Beacon shows you the areas to avoid and walks you around them."
  - Button "Next" (goes to booking), and a small source line: "Areas from official travel advice (New Zealand's SafeTravel)."
- The no-signal screen's header "A week later, in the small town" becomes "In a small town in India, no signal", since the India story is gone.
- Everything else stays as is. Step names and order in `web/js/onboarding.js` don't change.

## Approaches

1. Two screens (his map, then the same night with Beacon). Shown in Figma; David chose one screen.
2. **Chosen:** one screen with both routes on the same map.
3. Keep the India story as a second screen. Not chosen: David asked for the rest as is, and a longer onboarding.

## Notes

- The person is made up; the screen does not say he was hurt or died.
- The map is an illustration with real Lapa street names; the area and its source match `web/js/areas.js` (`rio-lapa-invalidos`, safetravel.govt.nz). David OK'd naming Lapa by approving this design.
- `onb-night.png` stays in the repo for now (unused), to keep the change small. My call.

## Later the same day (David, 2026-11-28)

- No small lines under the onboarding buttons (the source line, "Used on your phone…", "You see every answer…", "Only when you take a photo…").
- The booking check is out of first launch (not everyone is traveling). Home has a "Traveling? Check your hotel" card that opens it; once a booking is saved the card shows the hotel and the hospital warning.
- Police and ambulance numbers: where the phone is first; before that, the saved booking's country (from the map search); otherwise 112 (`numbersHere` in `js/emergency.js`).
- The no-signal, danger and SOS screens show those numbers and no India names; the US Embassy row is gone (the app can't call it). The no-signal map picture was re-exported from Figma with plain labels.
- Bug found on the way: without AI, the plain booking reader took an email header ("From: …") as the hotel when a "Date:" line had commas. It now skips email headers.
- Then David moved the booking check back into onboarding, near the end (after the scam check, before "Getting your city ready"): "Traveling somewhere new? Let Beacon scan your booking and find what you'll need", with Skip and "Skip for now". The Home card stays.
- Then the Rio story and the location ask became one screen: the story ends with "Allow location" (the separate "Walking back at night" screen is gone).
