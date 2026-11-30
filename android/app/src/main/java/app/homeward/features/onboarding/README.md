# features/onboarding/
First-launch flow, one file per step. The intro matches the Figma file "Beacon onboarding (new look)" (section "Onboarding v2, tinted"); the setup steps match the Figma page "Beacon v2".
- `OnboardingFlow.kt`: runs the steps in order, back goes one step back, marks done at the end.
- `OnboardingSteps.kt`: pure logic. Step order; "Continue" needs at least one contact; the progress bar skips the two picture screens (the intro and "Where are you staying?"); the words of "Where are you staying?".
- `OnboardingStore.kt`: remembers it is done (shown only once).
- `StepLayout.kt`: shared frame for the setup steps (progress bars, title, text, blue button).
- `IntroPages.kt`: pure data. The four intro screens (words, tints, picture layers, how fast each layer slides, what each asks for). Tested in `IntroPagesTest`.
- `IntroStep.kt` (the picture intro: four tinted screens she swipes through; pictures in `res/drawable-nodpi/intro_*.webp`, made from `docs/design/onboarding-figures/layers/`)
  -> `ContactsStep.kt` (her name, contacts, + location on "I'm OK") -> `PermissionsStep.kt` (SMS, notifications)
  -> `StayStep.kt` ("Where are you staying?", Figma "05 Where are you staying": her address, or Skip)
  -> `GetReadyStep.kt` (red zones, places to get help, safety pack, on-device AI, with live status).
- A screen of the intro asks for what it needs right there: the first has "Allow location" (the Android location question; a refusal shows one line and goes on), the last has "Add your people" (opens the contacts step).
- "Skip" on the intro goes to the contacts step, which still needs one person.
- "Where are you staying?" is one blue picture screen built from the intro's own pieces (`IntroPicture`, `IntroWords`, `introShapes` in `IntroStep.kt`; picture `res/drawable-nodpi/intro_5_stay.webp`, made from `docs/design/onboarding-figures/full_scenes/onb-5-stay.png`). She types her address and taps "Save this address": it is found on OpenStreetMap (needs a connection once), saved on the phone (`features/stay/`), and one line says what happened. The button then reads "Continue". "Skip" always goes on.
  - Different from the website on purpose: no "Find my hotel in my email" (this app has no email or booking reader), and the line under the headline does not promise the way back or a hospital check, because this app has no hospital check. Afterwards the saved place is a small home pin on Home's street map, and the house on Home's bar shows the walk there. Addresses are suggested while she types (`features/stay/StaySuggest.kt`).
