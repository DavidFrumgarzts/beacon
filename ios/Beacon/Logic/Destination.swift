import Foundation

// PURE LOGIC: a place or an address typed into Ask Beacon, as in a maps app ("233 S Wacker Dr", "directions to
// Millennium Park", "Navy Pier"), and the sentences Beacon says about the way there. The iOS twin of
// destinationFrom in web/js/trip.js and of goTo / wayText in web/live/js/app.js. Tested in DestinationTests.
enum Destination {
    private static let asked = regex(#"^(?:(?:show|give) me )?(?:the )?(?:directions?|route|way|walk|take me|navigate|walk me|get me|bring me|go|how (?:(?:do|can|would|should) (?:i|we) |to )(?:get|walk|go)|(?:i|we) (?:want|need|have|would like|'d like) to (?:get|walk|go)|(?:i'm|i am|we're|we are) (?:going|walking|heading))\s+to\s+(?:the\s+)?(.{2,80})$"#)
    private static let home = regex(#"^(my |the )?(hotel|start|home)$|^where i started$"#)
    private static let whereIs = regex(#"^(?:where is|where's|find|search for|show me|show)\s+(?:the\s+)?(.{2,80})$"#)
    private static let notAPlace = regex(#"\b(help|police|hospital|pharmacy|embassy|consulate|areas?|i|my|me|safe)\b"#)
    private static let street = regex(#"\b(street|st|avenue|ave|road|rd|drive|dr|boulevard|blvd|lane|ln|way|place|pl|court|ct|square|sq|parkway|pkwy|highway|hwy|rua|rue|calle|via|strasse|straße|avenida|av)\b"#)
    private static let numberFirst = regex(#"^\d+[a-z]?\s+\S+"#), numberLast = regex(#"\s\d+[a-z]?$"#)
    private static let question = regex(#"\b(is|are|what|why|who|when|safe|legit)\b"#)
    // Words that make a short text a question for Beacon, not a place. Unlike the website, a word may carry an
    // ending ("followed", "dangerous"), so "I think I'm being followed" is answered at once, with no map search first.
    private static let safetyWords = regex(#"\b(help|police|follow\w*|scared|danger\w*|unsafe|safe|hurt|hospital|doctor|sick|bleed\w*|pharmac\w*|medicine|emergency|number|call|scams?|legit|areas?|avoid|hotel|back|hi|hello|hey|thanks?|ok|yes|no)\b"#)

    // The place she wants to walk to, or nil when the text is a question for Beacon (help, safety, her hotel).
    static func from(_ text: String) -> String? {
        let t = bare(text)
        if let place = group(asked, t) { return has(home, place) ? nil : place.trimmingCharacters(in: .whitespaces) }
        if let place = group(whereIs, t), !has(notAPlace, place) { return place.trimmingCharacters(in: .whitespaces) }
        let words = t.split(whereSeparator: \.isWhitespace).count
        if words <= 10, has(numberFirst, t) || has(numberLast, t), has(street, t), !has(question, t) { return t }
        return nil
    }

    // The text without the "?" at its end. The iPhone keyboard types a curly apostrophe: read it as a plain one.
    static func bare(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: #"[?.!]+$"#, with: "", options: .regularExpression)
    }

    // A few words that aren't a question about safety ("Navy Pier", "Art Institute"): worth trying as a place nearby.
    static func mightBePlace(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return bare(t).split(whereSeparator: \.isWhitespace).count <= 6 && !t.hasSuffix("?") && !has(safetyWords, t)
    }

    // Beacon had nothing to say: before giving up, the text is tried as a place.
    static func gaveUp(_ answer: String) -> Bool { answer.range(of: #"don['\u{2019}]?t have that saved"#, options: [.regularExpression, .caseInsensitive]) != nil }

    static let maxWalkMetres = 8000

    // What Beacon says in the chat (the same sentences as the website).
    static let noLocation = "Turn on location first, so Beacon knows where the route starts."
    // With no connection: a name that isn't one of the saved places, and streets that aren't saved.
    static let offline = "Beacon can't look up new places without internet. Tap a place on the map, or Home."
    static let notSaved = "The streets for this walk aren't saved yet. With internet, Beacon saves the streets around you and where you're staying by itself."
    static func noStreets(online: Bool) -> String { online ? busy : notSaved }
    static let busy = "The map servers are busy. Try again in a minute."
    static func finding(_ dest: String) -> String { "Finding \(dest)…" }
    static func notFound(_ dest: String) -> String { "I couldn't find \"\(dest)\" on the map. Try the full address with the city." }
    static func tooFar(_ name: String, metres: Int) -> String { "\(name) is \(NearbyFeed.distance(metres)) away, too far for a walking route. Beacon's routes are for walking." }
    static func working(_ name: String) -> String { "Working out the way to \(name), around the areas to avoid…" }
    static func noRoute(_ name: String) -> String { "I couldn't find a walking route to \(name)." }
    static func nothingSaved(police: String) -> String { "I don't have that saved. Type a place or an address and I'll show the way there. In an emergency, call \(police)." }

    // The route as words: "2.9 km · 36 min on busy, lit streets." It says so when the route has to cross an area to avoid.
    static func wayText(_ r: WalkRouter.Route, fastest f: WalkRouter.Route?) -> String {
        if r.dangerMetres > 0 {
            return "\(NearbyFeed.distance(r.metres)) · \(r.minutes) min. There's no way around it: this route goes through an area to avoid for \(NearbyFeed.distance(r.dangerMetres)). Stay on the main road and keep your phone ready."
        }
        let extra = f.map { $0.minutes < r.minutes ? " \(r.minutes - $0.minutes) min longer than the fastest way, and it stays on busier streets." : "" } ?? ""
        return "\(NearbyFeed.distance(r.metres)) · \(r.minutes) min on busy, lit streets.\(extra)\((f?.dangerMetres ?? 0) > 0 ? " It goes around the areas to avoid." : "")"
    }

    // Apple's walking route, shown when it touches no area to avoid (QuickWalk). Nothing is said about the streets
    // themselves: only Beacon's own router knows which are busy and lit. The same sentence as the website.
    static func quickWayText(metres: Int) -> String {
        "\(NearbyFeed.distance(metres)) · \(QuickWalk.minutes(metres: metres)) min. No areas to avoid on the way."
    }

    // On the card under "No way around it", always in view.
    static let dangerAdvice = "Stay on the main road and keep your phone ready."

    // The card's description of the way: wayText's facts one by one, without what the card already shows. It says less
    // than wayText when the two could disagree: nothing about going around while any warning shows, and not "lit"
    // when part of the way is unlit or quiet.
    static func wayDetails(_ r: WalkRouter.Route, fastest f: WalkRouter.Route?, risks: WalkRisks, quietNote: String) -> [String] {
        guard r.dangerMetres == 0 else { return [] }
        let extra = f.flatMap { $0.minutes < r.minutes ? "\(r.minutes - $0.minutes) min longer than the fastest way, and it stays on busier streets." : nil }
        return [quietNote.isEmpty ? "On busy, lit streets." : nil, extra,
                (f?.dangerMetres ?? 0) > 0 && risks == .none ? goesAround : nil].compactMap { $0 }
    }
    static let goesAround = "It goes around the areas to avoid."
    static let quickWayDetails = "No areas to avoid on the way."

    // A place she tapped on the map (a shop, a museum, a police badge): its name on one line. nil = it has no name.
    static func tappedName(_ title: String?) -> String? {
        let name = (title ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return name.isEmpty ? nil : name
    }

    // What stops the route to a tapped place before the map servers are asked (the same sentences as for a typed
    // place); nil = work out the way.
    static func tapProblem(name: String, from here: GeoPoint?, to place: GeoPoint) -> String? {
        guard let here else { return noLocation }
        let far = Int(here.meters(to: place))
        return far > maxWalkMetres ? tooFar(name, metres: far) : nil
    }

    // Any route to a place in a red area has to end in it, whatever the rest of the card says.
    static func insideText(_ name: String) -> String { "\(name) itself is inside an area to avoid." }

    // Under a route made from saved streets. The map behind the line can be blank with no connection, so it also
    // lists the streets, in order.
    static func savedWayText(_ steps: [WalkRouter.Step]) -> String {
        let list = steps.prefix(8).map { "\($0.name) \(NearbyFeed.distance($0.m))" }.joined(separator: ", then ")
        return "Made from streets saved on your phone." + (list.isEmpty ? "" : " \(list)" + (steps.count > 8 ? ", then follow the blue line." : "."))
    }

    // Which saved place she means by name (no connection): the same name, or one containing what she typed.
    static func savedMatch(_ typed: String, in names: [String]) -> Int? {
        func plain(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).trimmingCharacters(in: .whitespacesAndNewlines) }
        let t = plain(typed), all = names.map(plain)
        guard !t.isEmpty else { return nil }
        return all.firstIndex(of: t) ?? (t.count >= 4 ? all.firstIndex { $0.contains(t) } : nil)
    }

    // Nominatim search for a place near her. nearOnly: only places inside the box around her (±0.25°).
    static func searchURL(_ name: String, near: GeoPoint, city: String, nearOnly: Bool) -> URL? {
        let d = 0.25
        var parts = URLComponents(string: "https://nominatim.openstreetmap.org/search")
        parts?.queryItems = [URLQueryItem(name: "format", value: "jsonv2"), URLQueryItem(name: "limit", value: "1"), URLQueryItem(name: "accept-language", value: "en"),
                             URLQueryItem(name: "viewbox", value: Fixed.format("%.5f,%.5f,%.5f,%.5f", near.lng - d, near.lat + d, near.lng + d, near.lat - d))]
            + (nearOnly ? [URLQueryItem(name: "bounded", value: "1")] : [])
            + [URLQueryItem(name: "q", value: nearOnly || city.isEmpty ? name : "\(name), \(city)")]
        return parts?.url
    }

    private static func regex(_ pattern: String) -> NSRegularExpression { try! NSRegularExpression(pattern: pattern, options: .caseInsensitive) }
    private static func has(_ re: NSRegularExpression, _ s: String) -> Bool { re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
    private static func group(_ re: NSRegularExpression, _ s: String) -> String? {
        guard let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range(at: 1), in: s) else { return nil }
        return String(s[r])
    }
}
