# AI/
Every AI call goes through here.
- `AiModels.swift`: the models. `askHybrid` = Apple's on-device model first (works offline), Gemini in the cloud as fallback. `askCloudResearch` = cloud with Google Search. `onDevice` says whether this iPhone can answer by itself.
- `askOnlyOnDevice` (in `AiModels.swift`): private things ("How is she?", her location). Apple's model through Firebase AI Logic, never the cloud (web `ONLY_ON_DEVICE`).
- `AiModels.ask(prompt, mode:)` runs a feature in its mode: `preferOnDevice` = the hybrid model, `onlyOnDevice` = Apple's model only, `onlyInCloud` = Gemini only.
- `AiFeatures.swift`: the mode map, one entry per AI feature with its name and why (same keys and words as `web/js/ai.js` FEATURES). `iPhoneOnly` holds the ones the web doesn't have (the safe walk note).
- `AiLog.swift`: the last 20 answers for the "AI in Beacon" screen: feature, where it ran, mode, when. No question or answer text. `AiLog.record(feature:source:mode:)`, `AiLog.entries` (UserDefaults "beacon.ailog").
- `askAboutImage` sends a photo with the prompt, in the feature's mode: prefer on device = the hybrid model (the SDK refuses images for Apple's model, so a photo always goes to the cloud), only on device, or only in cloud.
- `AiAnswer.swift`: what a call returns (the text, and whether it ran on the device), plus the timeout helper.
- `AiModels+Booking.swift`: reads a hotel booking into fixed fields (structured output, `@Generable`), in the feature's mode.

Each caller has a non-AI fallback, so nothing breaks when AI is unavailable.
On-device inference only runs while the app is in the foreground. The simulator cannot run Apple's model at all (it reports "available" but refuses every request), so there the answer comes from the cloud, or from the saved rules when App Check has no registered token.
