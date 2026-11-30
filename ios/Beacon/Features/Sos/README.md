# Features/Sos/
- `SosFlow.swift`: compose screen first, active screen after Send; hosts the Messages sheet.
- `SosComposeScreen.swift`: say what's happening (type, dictate, quick picks), check the text, Send.
- `SosActiveScreen.swift`: what happened to the text and the live link, the text, what to do now, a phrase to show someone, last update, end the SOS.
- `ForMeCard.swift`: the red call button, the nearest open place to get help, then the reviewed steps (Figma "09" order).
- `SosMessageWriter.swift`: `SosPrompt` + the hybrid AI rewrite of her words into one sentence (plain sentence as fallback).

Only the simulator is in test mode (`App/TestMode.swift`): nothing is sent or dialed, and the screens say so. On a real iPhone, alerts and calls are always real.
