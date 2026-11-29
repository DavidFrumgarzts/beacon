import Foundation

// The one line on the route card that says how to walk it. Written by Apple's on-device model through Firebase
// AI Logic when the iPhone has one: ONLY_ON_DEVICE, because it describes where she is walking tonight, and that
// never goes to a cloud model (web/js/ai.js FEATURES uses the same rule for her location). With no model, the plain
// street list answers instead ("No AI: saved answer").
enum WalkNote {
    static let feature = "walkNote", mode = "only_on_device"

    // The facts the model may use, and nothing else.
    static func prompt(_ w: CityService.Walk) -> String {
        var facts = ["Walk: \(w.minutes) minutes, \(NearbyFeed.distance(w.metres)), to \(w.to.name).", "Streets in order: \(w.stepsText)"]
        if w.avoidedAreas > 0 { facts.append("It goes around \(w.avoidedAreas == 1 ? "an area" : "\(w.avoidedAreas) areas") to avoid at night.") }
        if !w.zoneLine.isEmpty { facts.append(w.zoneLine) }
        if !w.quietNote.isEmpty { facts.append(w.quietNote) }
        return """
        You help a traveler walk safely at night. Using only these facts, write one or two short, calm sentences telling her which streets to take. \
        Plain words, no lists, no emojis, no warnings that are not in the facts.
        \(facts.joined(separator: "\n"))
        """
    }

    // nil when no model answered (the card keeps the plain steps). Logged for "AI in Beacon" either way.
    static func write(_ w: CityService.Walk) async -> AiAnswer? {
        guard !w.stepsText.isEmpty else { return nil }
        let answer = try? await AiModels.askOnDevice(prompt(w))
        let usable = answer.flatMap { $0.text.isEmpty || $0.text.count > 280 ? nil : $0 }
        AiLog.record(feature: feature, source: usable == nil ? nil : "on_device", mode: mode)
        return usable
    }
}
