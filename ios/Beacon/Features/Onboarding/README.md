# Features/Onboarding/
First-launch flow: the picture intro, then one file per setup step (Figma "Beacon onboarding (new look)" for the intro, "Beacon v2" for the steps).
- `OnboardingFlow.swift`: runs the steps in order; marks setup done at the end. `OnboardingSteps.swift`: pure logic, the order and the "at least one contact" rule.
- `StepLayout.swift`: shared frame (progress bars, back arrow, title, blue button) and the `FeatureRow` card.
- `IntroScreen.swift`: the four tinted picture screens she swipes through first (walk, no signal, SOS, people). The tint blends and the picture's layers slide as she swipes. The first screen's button asks iOS for her location; the last one's opens contacts; Skip goes to contacts too. Pages, words and speeds: `Logic/IntroPages.swift`. Pictures: `Assets.xcassets/intro_*` (`sh ios/scripts/sync-intro.sh`).
- `ContactsStep.swift`: who should hear from you (also `ContactsScreen`, opened from Home). `ContactsEditor.swift`: her name, how to refer to her, the list and the add form. `ContactPicker.swift`: iOS's contact picker (no permission needed).
- `GetReadyStep.swift`: what is saved for offline use, and whether Apple's on-device AI can answer on this iPhone.
