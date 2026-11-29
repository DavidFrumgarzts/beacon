# AI/
Every AI call goes through here.
- `AiModels.swift`: the models. `askHybrid` = Apple's on-device model first (works offline), Gemini in the cloud as fallback. `askCloudResearch` = cloud with Google Search. `onDevice` says whether this iPhone can answer by itself.
- `AiAnswer.swift`: what a call returns (the text, and whether it ran on the device), plus the timeout helper.
- `askOnDevice` (in `AiModels.swift`): ONLY_ON_DEVICE features, Apple's model through the same Firebase AI Logic session, no cloud behind it (the walk note: her route never leaves the phone).
- `AiLog.swift`: the "AI in Beacon" log: feature, where it ran, mode, date. Never the prompt or the answer. Newest 20, UserDefaults `beacon.ailog`.

Each caller has a non-AI fallback, so nothing breaks when AI is unavailable.
On-device inference only runs while the app is in the foreground. The simulator cannot run Apple's model at all (it reports "available" but refuses every request), so there the answer comes from the cloud, or from the saved rules when App Check has no registered token.
