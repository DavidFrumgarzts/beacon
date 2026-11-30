import Foundation

// PURE LOGIC: builds the prompt for Ask Beacon. The on-device model is small and can't search, so we
// hand it every fact it may use: the saved numbers, phrases, red zones and the closest open places.
// It only rewrites those into an answer. Same facts and wording as Android's AskBeaconPrompt.kt.
enum AskBeaconPrompt {
    // `earlier` is the last few question/answer pairs of this chat, oldest first, so a follow-up like
    // "how far is it?" makes sense. Each request is single-turn; the model has no memory of its own.
    // `areas` = the areas to avoid researched for the city she is in (AvoidArea.lines), when there are any.
    // `pack` is already for where she is (LocalHelp): no embassy, streets or phrases from another country's pack.
    // `numbersKnown` false = this country's numbers aren't saved, so they are 112 (same words as web/live/js/app.js).
    static func build(question: String, pack: SafetyPack, here: GeoPoint?, hour: Int, earlier: [(q: String, a: String)] = [], areas: [String] = [], numbersKnown: Bool = true) -> String {
        return """
        You are Beacon, a calm safety helper for a traveler\(pack.city.isEmpty ? "" : " in \(pack.city), \(pack.country)"). It is \(NearbyFeed.clock(hour)).
        Answer the question using ONLY the facts below. Copy phone numbers and names exactly.
        If asked whether the area is OK, use the distances and hours under "Streets to avoid", and name a safer street or place.
        If the facts don't cover it, say "\(Destination.nothingSaved(police: pack.police))"
        Write at most 3 short steps, plain words, no headings.
        \(AskScope.rules)

        FACTS
        \(facts(pack: pack, here: here, hour: hour, areas: areas, numbersKnown: numbersKnown))

        EARLIER IN THIS CHAT
        \(chatText(earlier) ?? "(nothing yet)")

        QUESTION: \(question)
        """
    }

    // The saved facts alone, also sent to the askBeacon function (Gemini with Google Search) so it copies
    // numbers and places exactly instead of searching for them.
    static func facts(pack: SafetyPack, here: GeoPoint?, hour: Int, areas: [String] = [], numbersKnown: Bool = true) -> String {
        let zones = pack.zones.filter { $0.level != .safer }.map { zone -> String in
            let away = here.map { "\(Int(ZoneChecker.distanceToZone($0, zone))) m from you. " } ?? ""
            let now = ZoneChecker.isRisky(zone, hour: hour) ? "risky right now" : "fine at this hour"
            return "- \(zone.name): \(away)Avoid from \(NearbyFeed.clock(zone.riskyFromHour)) to \(NearbyFeed.clock(zone.riskyToHour)) (\(now)). \(zone.reasons.first ?? "")"
        }.joined(separator: "\n")
        let safer = pack.zones.filter { $0.level == .safer }.map(\.name).joined(separator: ", ")
        let places = pack.safePlaces
            .filter { SafePlacePicker.isOpen($0, hour: hour) }
            .map { place in (place, here.map { Int($0.meters(to: place.point)) }) }
            .sorted { ($0.1 ?? Int.max) < ($1.1 ?? Int.max) }
            .prefix(5)
            .map { place, meters in "- \(place.name) (\(place.kind))\(meters.map { ", \($0) m away" } ?? ""), \(place.open24h ? "open 24h" : "open now")" }
            .joined(separator: "\n")
        let phrases = pack.localPhrases.prefix(6).map { "- \($0.english) = \($0.local)" }.joined(separator: "\n")
        return """
        Police: \(pack.police). Ambulance: \(pack.ambulance).\(numbersKnown ? "" : " (112 works from most mobile phones; this country's own numbers aren't saved.)")\(pack.embassyPhone.isEmpty ? "" : " Embassy: \(pack.embassyName), \(pack.embassyPhone).")
        Streets to avoid:
        \(zones.isEmpty ? "(none saved here)" : zones)
        Busier, safer streets: \(safer.isEmpty ? "(none saved here)" : safer)\(areas.isEmpty ? "" : "\nAreas to avoid at night here:\n" + areas.map { "- \($0)" }.joined(separator: "\n"))
        Closest open places to get help:
        \(places.isEmpty ? "(none saved here)" : places)
        Local phrases:
        \(phrases.isEmpty ? "(none saved here)" : phrases)
        """
    }

    // The last two question/answer pairs, oldest first; nil when there are none.
    static func chatText(_ earlier: [(q: String, a: String)]) -> String? {
        let chat = earlier.suffix(2).map { "Traveler: \($0.q)\nBeacon: \($0.a)" }.joined(separator: "\n")
        return chat.isEmpty ? nil : chat
    }

    // Used when nothing else can answer: the facts that matter most, with no AI involved.
    static func fallback(_ pack: SafetyPack) -> String {
        "I couldn't work that out right now. Police: \(pack.police). Ambulance: \(pack.ambulance)." + (pack.embassyPhone.isEmpty ? "" : " \(pack.embassyName): \(pack.embassyPhone).")
    }
}
