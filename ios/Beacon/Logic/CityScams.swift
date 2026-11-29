import Foundation

// PURE LOGIC: scams travelers report in the city you're in (the iOS port of web/js/cityscams.js).
// While online, Beacon asks the cloud model once a day what it knows about scams in this city and saves
// the list on the phone, so it still shows with no signal. Search grounding isn't free, so (as on the web)
// the list comes from what the model already knows: no links, and every item is marked "not checked".
// The city's own saved pack can bring researched scams too (the bundled Rio pack has four); those win.
struct Scam: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var title: String
    var kind: String = "Other"          // Money | Taxi | Tour | Shop | Ticket | Other
    var level: String = "Careful"       // Avoid | Careful
    var looksLike: [String] = []
    var `where`: String = ""
    var whatHappens: String = ""
    var travelersSay: String = ""
    var whatToDo: String = ""
    var saferOption: String = ""
    var sources: [String] = []
    var reports: Int = 0
    var fromMemory: Bool = false

    init(id: String, title: String, kind: String = "Other", level: String = "Careful", looksLike: [String] = [], where place: String = "",
         whatHappens: String = "", travelersSay: String = "", whatToDo: String = "", saferOption: String = "", sources: [String] = [], reports: Int = 0, fromMemory: Bool = false) {
        self.id = id; self.title = title; self.kind = kind; self.level = level; self.looksLike = looksLike; self.where = place
        self.whatHappens = whatHappens; self.travelersSay = travelersSay; self.whatToDo = whatToDo; self.saferOption = saferOption
        self.sources = sources; self.reports = reports; self.fromMemory = fromMemory
    }

    private enum CodingKeys: String, CodingKey { case id, title, kind, level, looksLike, signs, `where`, whatHappens, travelersSay, whatToDo, saferOption, sources, reports, fromMemory }

    // Tolerant: a pack's scams have no id and call looksLike "signs".
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decode(String.self, forKey: .title)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? CityScams.slug(title)
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "Other"
        level = try c.decodeIfPresent(String.self, forKey: .level) ?? "Careful"
        looksLike = try c.decodeIfPresent([String].self, forKey: .looksLike) ?? c.decodeIfPresent([String].self, forKey: .signs) ?? []
        `where` = try c.decodeIfPresent(String.self, forKey: .where) ?? ""
        whatHappens = try c.decodeIfPresent(String.self, forKey: .whatHappens) ?? ""
        travelersSay = try c.decodeIfPresent(String.self, forKey: .travelersSay) ?? ""
        whatToDo = try c.decodeIfPresent(String.self, forKey: .whatToDo) ?? ""
        saferOption = try c.decodeIfPresent(String.self, forKey: .saferOption) ?? ""
        sources = try c.decodeIfPresent([String].self, forKey: .sources) ?? []
        reports = try c.decodeIfPresent(Int.self, forKey: .reports) ?? 0
        fromMemory = try c.decodeIfPresent(Bool.self, forKey: .fromMemory) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(title, forKey: .title); try c.encode(kind, forKey: .kind); try c.encode(level, forKey: .level)
        try c.encode(looksLike, forKey: .looksLike); try c.encode(`where`, forKey: .where); try c.encode(whatHappens, forKey: .whatHappens)
        try c.encode(travelersSay, forKey: .travelersSay); try c.encode(whatToDo, forKey: .whatToDo); try c.encode(saferOption, forKey: .saferOption)
        try c.encode(sources, forKey: .sources); try c.encode(reports, forKey: .reports)
        if fromMemory { try c.encode(true, forKey: .fromMemory) }
    }

    var avoid: Bool { level == "Avoid" }
}

// What is saved for one city: { savedAt, scams, triedAt? } (milliseconds, as on the web).
struct SavedScams: Codable, Equatable, Sendable {
    var savedAt: Double = 0
    var scams: [Scam] = []
    var triedAt: Double?
}

enum CityScams {
    static let kinds = ["Money", "Taxi", "Tour", "Shop", "Ticket", "Other"]
    static let day: Double = 24 * 3600_000
    static let hour: Double = 3600_000

    // The same list, from what the model already knows. No searching and no links: a model writing links
    // from memory can make them up. (Same words as web/js/cityscams.js memoryPrompt.)
    static func memoryPrompt(city: String, country: String) -> String {
        """
        A traveler just arrived in \(city), \(country). From what you know, list the scams and rip-offs travelers most often report in \(city).
        Cover each kind: money exchange and ATMs, taxis and ride apps, airport arrivals, tours and tickets, shops and restaurants, street hustles and fake officials, pickpocketing spots.
        Only include scams you are confident are commonly reported there. Don't invent prices or places.
        Return ONLY a JSON list of up to 20 items, most reported first. Each item:
        {"id":"short-kebab-id","title":"short name","kind":"Money|Taxi|Tour|Shop|Ticket|Other","level":"Avoid|Careful",
         "looksLike":["what you would SEE in a photo, 2-5 short phrases"],"where":"streets or places","whatHappens":"one or two sentences",
         "whatToDo":"one plain instruction","saferOption":"a safer choice, or empty"}
        """
    }

    // The model's answer -> a clean list. Items without what-it-looks-like or what-to-do are dropped, and so
    // are searched items without an https source. fromMemory: no source needed, any links are dropped, and
    // each item is marked so the screen says it wasn't checked.
    static func readResearch(_ text: String?, fromMemory: Bool = false) -> [Scam] {
        guard let list = jsonList(text) else { return [] }
        var seen = Set<String>()
        return list.compactMap { any -> Scam? in
            guard let x = any as? [String: Any] else { return nil }
            let sources = ((x["sources"] as? [Any]) ?? []).compactMap { $0 as? String }.filter(isHttps).prefix(5)
            let looksLike = ((x["looksLike"] as? [Any]) ?? []).map { str($0, 80) }.filter { !$0.isEmpty }.prefix(6)
            let title = str(x["title"], 80), whatToDo = str(x["whatToDo"], 300)
            let id = slug((x["id"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? title)
            guard !title.isEmpty, !whatToDo.isEmpty, !id.isEmpty, !looksLike.isEmpty, fromMemory || !sources.isEmpty, !seen.contains(id) else { return nil }
            seen.insert(id)
            let kind = x["kind"] as? String ?? ""
            let level = (x["level"] as? String ?? "").lowercased()
            return Scam(id: id, title: title, kind: kinds.contains(kind) ? kind : "Other", level: level == "avoid" ? "Avoid" : "Careful",
                        looksLike: Array(looksLike), where: str(x["where"], 200), whatHappens: str(x["whatHappens"], 400),
                        travelersSay: fromMemory ? "" : str(x["travelersSay"], 400), // a model can't quote real reports from memory
                        whatToDo: whatToDo, saferOption: str(x["saferOption"], 200), sources: fromMemory ? [] : Array(sources), fromMemory: fromMemory)
        }
    }

    // Look the city up again? Only online; not within an hour of the last try; when nothing is saved or it's a day old.
    static func needsResearch(_ saved: SavedScams?, now: Double, online: Bool) -> Bool {
        guard online else { return false }
        if let tried = saved?.triedAt, now - tried < hour { return false }
        return (saved?.scams.isEmpty ?? true) || now - (saved?.savedAt ?? 0) > day
    }

    // The first list wins; a second-list item with the same id or title is dropped.
    static func merge(_ first: [Scam], _ second: [Scam]) -> [Scam] {
        let ids = Set(first.map(\.id)), titles = Set(first.map { $0.title.lowercased() })
        return first + second.filter { !ids.contains($0.id) && !titles.contains($0.title.lowercased()) }
    }

    // The line saying where a warning comes from.
    static func origin(_ scam: Scam, city: String) -> String {
        if scam.fromMemory { return "From what AI knows about \(city). Not checked against reports." }
        return "From reports saved for \(city)\(scam.reports > 0 ? " · \(scam.reports) reports" : "")"
    }

    // The line under the title: where the list comes from and whether it is being updated.
    static func status(city: String, researching: Bool, savedAt: Double, fromMemory: Bool, timeZone: TimeZone = .current) -> String {
        if researching { return "Looking up the latest reports for \(city)…" }
        guard savedAt > 0 else { return "Saved on this phone. Works with no signal." }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US"); f.timeZone = timeZone; f.setLocalizedDateFormatFromTemplate("MMM d")
        let day = f.string(from: Date(timeIntervalSince1970: savedAt / 1000))
        return fromMemory ? "Some added \(day) from what AI knows, not checked. Works with no signal." : "Updated from the web \(day). Works with no signal."
    }

    // "Município do Rio de Janeiro" -> "Rio de Janeiro" (same as web/js/trip.js cleanCity).
    static func cleanCity(_ name: String) -> String {
        name.replacingOccurrences(of: #"\s+(Municipal Corporation|Municipal Council|Municipality|Metropolitan (Municipality|Area|City)|City Council|Nagar Nigam)$"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"^(Município de|Município do|Municipio de|Municipality of|City of)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespaces)
    }

    static func slug(_ s: String) -> String {
        let lowered = s.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
        return String(lowered.trimmingCharacters(in: CharacterSet(charactersIn: "-")).prefix(60))
    }

    private static func str(_ x: Any?, _ max: Int) -> String {
        guard let s = x as? String else { return "" }
        return String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(max))
    }

    private static func isHttps(_ u: String) -> Bool { u.range(of: #"^https://[^\s"<>]+$"#, options: .regularExpression) != nil }

    // The JSON list inside the model's answer (it may wrap it in prose or a code fence).
    private static func jsonList(_ text: String?) -> [Any]? {
        guard let t = text, let a = t.firstIndex(of: "["), let b = t.lastIndex(of: "]"), a < b else { return nil }
        return (try? JSONSerialization.jsonObject(with: Data(t[a...b].utf8))) as? [Any]
    }
}
