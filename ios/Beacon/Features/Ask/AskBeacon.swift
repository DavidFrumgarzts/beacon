import FirebaseFunctions
import Foundation

// One answer in the chat: the text, and where it was written (nil = no AI, a saved rule answered).
struct BeaconAnswer: Equatable, Sendable {
    var text: String
    var ranOnDevice: Bool?
}

// HYBRID AI: answers a question from the saved safety pack. Runs on the iPhone when Apple's model is
// there (so it works with no signal). When the saved facts don't cover the question, or this iPhone has no
// model, the askBeacon function answers online with Gemini and Google Search (as the website does). It never
// fails: when no AI can answer, plain rules over the same pack do (AskBeaconRules).
enum AskBeacon {
    static func answer(question: String, earlier: [(q: String, a: String)], pack: SafetyPack, here: GeoPoint?, hour: Int = Clock.hour, areas: [String] = [], numbersKnown: Bool = true) async -> BeaconAnswer {
        let prompt = AskBeaconPrompt.build(question: question, pack: pack, here: here, hour: hour, earlier: earlier, areas: areas, numbersKnown: numbersKnown)
        let feature = AiFeatures.ask
        // 1. Apple's model, when this iPhone has it: free and offline. Kept unless it says the facts don't
        //    cover it, or calls it off-topic: it's a small model, so a stronger one gets to decide that when there is one.
        var calledOffTopic = false
        if AiModels.onDevice == .ready, let ai = try? await AiModels.ask(prompt, mode: .onlyOnDevice), !ai.text.isBlank, !Destination.gaveUp(ai.text) {
            calledOffTopic = AskScope.isOffTopic(ai.text)
            if !calledOffTopic {
                AiLog.record(feature: feature.key, source: ai.source, mode: feature.mode.rawValue)
                return BeaconAnswer(text: ai.text, ranOnDevice: true)
            }
        }
        // 2. Online: Gemini with Google Search, given the same saved facts (numbers, places, areas) to copy.
        let facts = AskBeaconPrompt.facts(pack: pack, here: here, hour: hour, areas: areas, numbersKnown: numbersKnown)
        if let text = await searched(question: question, city: pack.city, country: pack.country, facts: facts, earlier: AskBeaconPrompt.chatText(earlier) ?? "") {
            AiLog.record(feature: feature.key, source: "in_cloud", mode: feature.mode.rawValue)
            return BeaconAnswer(text: text, ranOnDevice: false)
        }
        // 3. Offline or over the day's limit: the hybrid model over the saved facts, then the plain rules.
        //    Off-topic gets the one fixed reply, but never someone who may be in trouble: the plain rules answer them.
        if calledOffTopic, !AskScope.isUrgent(question) { return BeaconAnswer(text: AskScope.offTopic, ranOnDevice: true) }
        if !calledOffTopic, let ai = try? await AiModels.ask(prompt, mode: feature.mode), !ai.text.isBlank {
            let off = AskScope.isOffTopic(ai.text)
            if !off || !AskScope.isUrgent(question) {
                AiLog.record(feature: feature.key, source: ai.source, mode: feature.mode.rawValue)
                return BeaconAnswer(text: off ? AskScope.offTopic : ai.text, ranOnDevice: ai.ranOnDevice)
            }
        }
        AiLog.record(feature: feature.key, source: nil, mode: feature.mode.rawValue)
        return BeaconAnswer(text: AskBeaconRules.answer(question: question, pack: pack, here: here, hour: hour), ranOnDevice: nil)
    }

    // The askBeacon Cloud Function (us-central1, App Check enforced, capped per person and per day): nil on any failure.
    @MainActor
    private static func searched(question: String, city: String, country: String, facts: String, earlier: String) async -> String? {
        guard FirebaseSetup.started else { return nil }
        if FirebaseSetup.uid == nil { await FirebaseSetup.waitForSignIn() }
        guard FirebaseSetup.uid != nil else { SyncLog.note("askBeacon: not signed in"); return nil }
        let callable = Functions.functions(region: "us-central1").httpsCallable("askBeacon")
        callable.timeoutInterval = 45
        do {
            let result = try await callable.call(["question": question, "city": city, "country": country, "facts": facts, "earlier": earlier])
            guard let data = result.data as? [String: Any], let text = (data["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
            SyncLog.note("askBeacon: answered")
            return text
        } catch {
            SyncLog.note("askBeacon failed: \(error.localizedDescription)")
            return nil
        }
    }
}
