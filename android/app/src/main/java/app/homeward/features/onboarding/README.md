# features/onboarding/
First-launch flow, one file per step. The intro matches the Figma file "Beacon onboarding (new look)" (section "Onboarding v2, tinted"); the setup steps match the Figma page "Beacon v2".
- `OnboardingFlow.kt`: runs the steps in order, back goes one step back, marks done at the end.
- `OnboardingSteps.kt`: pure logic. Step order; "Continue" needs at least one contact; the progress bar skips the intro.
- `OnboardingStore.kt`: remembers it is done (shown only once).
- `StepLayout.kt`: shared frame for the setup steps (progress bars, title, text, blue button).
- `IntroPages.kt`: pure data. The four intro screens (words, tints, picture layers, how fast each layer slides, what each asks for). Tested in `IntroPagesTest`.
- `IntroStep.kt` (the picture intro: four tinted screens she swipes through; pictures in `res/drawable-nodpi/intro_*.webp`, made from `docs/design/onboarding-figures/layers/`)
  -> `ContactsStep.kt` (her name, contacts, + location on "I'm OK") -> `PermissionsStep.kt` (SMS, notifications)
  -> `GetReadyStep.kt` (red zones, places to get help, safety pack, on-device AI, with live status).
- A screen of the intro asks for what it needs right there: the first has "Allow location" (the Android location question; a refusal shows one line and goes on), the last has "Add your people" (opens the contacts step).
- "Skip" on the intro goes to the contacts step, which still needs one person.
