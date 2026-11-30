# ios/BeaconTests
Unit tests for the pure logic. They run inside the app on the simulator and read shared files straight from the repo.
- `Vectors.swift`, `Repo.swift`: load `shared/test-vectors/` and other repo files.
- `SharedVectorsTests.swift`, `IncidentMachineVectorsTests.swift`: all nine shared vector files. A new vector file fails `testEveryVectorFileIsRun` until it is run here.
- `SafetyPackTests.swift`: the bundled pack is the shared fixture; unknown and missing fields.
- `SmallLogicTests.swift`: distance, coordinates, clock words, phone numbers, check-in text, projection, heading, profile wording, setup order.
- `AskBeaconTests.swift`: the prompt carries only saved facts; the no-AI rules.
- `SosWordingTests.swift`: the SOS writer always returns a sentence; the "sent" screen never overclaims.
- `IncidentViewTests.swift`: what the SOS screens are given; the saved incident has the shared schema's fields.
- `ScamCheckTests.swift`: the scam check's prompt, reading the model's pick, the no-AI word match, photo shrinking.
- `IntroPagesTests.swift`: the picture intro: four screens in the website's order and words, red only on SOS, layers and speeds, what each screen asks for, and the pictures match `docs/design/onboarding-figures/layers/`.
- `StayPageTests.swift`: "Where are you staying?": the website's words, only the choices that work on an iPhone, the messages, a typed address saved like a booking, the picture matches `docs/design/onboarding-figures/full_scenes/`.
- `AssetsInSyncTests.swift`: the map pictures match `docs/design/landmarks/`.
- `AreaLookupTests.swift`: another city's areas to avoid: which city a question names (the website's cases), small shapes, the 20 km rule, reading the server's answer, the wording.
