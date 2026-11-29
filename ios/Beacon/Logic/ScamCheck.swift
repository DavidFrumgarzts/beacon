import Foundation

// The scam check's knowledge and rules: scams reported in a city, and which one a photo (or her words) shows.
// A port of web/js/scams.js and web/js/cityscams.js. The AI only picks WHICH saved scam a photo shows (or none);
// the verdict is that scam's saved level, never the AI's opinion. With no AI, her words are matched against the
// saved signs (plain rules), and words alone never say "looks fair".

// One scam reported in a city. Same JSON keys as the web's saved scam lists, so a list saved there reads here.
struct ScamWarning: Codable, Equatable, Sendable {
    var id: String
    var title: String
    var kind: String = "Other"          // Money, Taxi, Tour, Shop, Ticket, Other
    var level: String = "Careful"       // Avoid or Careful
    var looksLike: [String] = []        // what you'd see in a photo (researched lists)
    var signs: [String] = []            // the same, in the built-in lists
    var `where`: String = ""
    var whatHappens: String = ""
    var travelersSay: String = ""
    var whatToDo: String
    var saferOption: String = ""
    var sources: [String] = []
    var reports: Int = 0
    var fromMemory: Bool = false

    var cues: [String] { signs.isEmpty ? looksLike : signs }

    init(id: String, title: String, kind: String, level: String, signs: [String], where: String, whatToDo: String, saferOption: String = "", reports: Int = 0, sources: [String] = []) {
        self.id = id; self.title = title; self.kind = kind; self.level = level; self.signs = signs
        self.where = `where`; self.whatToDo = whatToDo; self.saferOption = saferOption; self.reports = reports; self.sources = sources
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decode(String.self, forKey: .title)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ScamCheck.slug(title)
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "Other"
        level = try c.decodeIfPresent(String.self, forKey: .level) ?? "Careful"
        looksLike = try c.decodeIfPresent([String].self, forKey: .looksLike) ?? []
        signs = try c.decodeIfPresent([String].self, forKey: .signs) ?? []
        `where` = try c.decodeIfPresent(String.self, forKey: .where) ?? ""
        whatHappens = try c.decodeIfPresent(String.self, forKey: .whatHappens) ?? ""
        travelersSay = try c.decodeIfPresent(String.self, forKey: .travelersSay) ?? ""
        whatToDo = try c.decode(String.self, forKey: .whatToDo)
        saferOption = try c.decodeIfPresent(String.self, forKey: .saferOption) ?? ""
        sources = try c.decodeIfPresent([String].self, forKey: .sources) ?? []
        reports = try c.decodeIfPresent(Int.self, forKey: .reports) ?? 0
        fromMemory = try c.decodeIfPresent(Bool.self, forKey: .fromMemory) ?? false
    }
}

// What the check says. `walk` / `careful` come from a matched scam's level; `unknown` = no saved scam matches.
struct ScamVerdict: Equatable, Sendable {
    enum Level: String, Sendable { case walk, careful, unknown }
    var level: Level
    var why: String
    var whatToDo: String
    var saferOption: String
    var warning: ScamWarning?
    var seen: String = ""               // what the AI says is in the photo, or what she typed
}

enum ScamCheck {
    static let kinds = ["Money", "Taxi", "Tour", "Shop", "Ticket", "Other"]

    // What to do when nothing saved matches, by kind (web TIP).
    static let tip: [String: String] = [
        "Money": "Use a bank ATM and decline the conversion it offers.",
        "Taxi": "Use the official taxi desk or a ride app, and agree the price first.",
        "Tour": "Agree the full price before you start.",
        "Shop": "Check the amount on the card machine before you pay.",
        "Ticket": "Buy tickets only at the official counter.",
        "Other": "If someone insists, say no and keep walking.",
    ]

    // The scams saved for a city. Built-in demo lists (approximate), the same as the web's scamPacks.
    static func scams(forCity city: String) -> [ScamWarning] {
        let c = city.lowercased()
        if c.contains("rio") { return rio }
        if c.contains("bucharest") || c.contains("bucurești") { return bucharest }
        return []
    }

    // MARK: The photo check (AI picks which saved scam, or none)

    static func matchPrompt(city: String, scams: [ScamWarning]) -> String {
        let list = scams.map { "\($0.id): \($0.title) — looks like: \($0.cues.joined(separator: "; "))" }.joined(separator: "\n")
        return """
        A traveler in \(city) took this photo and wants to know if it's a scam. Compare it ONLY with this list of scams reported in \(city):
        \(list)
        Pick the one item the photo clearly shows, or "none" if it shows none of them. Don't guess from a weak resemblance.
        Return ONLY JSON: {"match":"<id or none>","seen":"what is in the photo, max 15 words","kind":"Money|Taxi|Tour|Shop|Ticket|Other"}
        """
    }

    struct Match: Equatable, Sendable {
        var warning: ScamWarning?
        var seen: String
        var kind: String
    }

    // The model's answer -> which saved scam (or none), or nil when the answer isn't readable JSON.
    static func readMatch(_ text: String, scams: [ScamWarning]) -> Match? {
        guard let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close,
              let object = try? JSONSerialization.jsonObject(with: Data(text[open...close].utf8)) as? [String: Any],
              let match = object["match"] as? String else { return nil }
        let seen = ((object["seen"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let kind = object["kind"] as? String ?? ""
        return Match(warning: scams.first { $0.id == match }, seen: String(seen.prefix(120)), kind: kinds.contains(kind) ? kind : "Other")
    }

    static func verdict(for m: Match) -> ScamVerdict {
        guard let w = m.warning else {
            return ScamVerdict(level: .unknown, why: "", whatToDo: tip[m.kind] ?? tip["Other"]!, saferOption: "", warning: nil, seen: m.seen)
        }
        return found(w, seen: m.seen)
    }

    // MARK: Plain rules (no AI): her words against the saved signs

    static func judge(text: String, kind: String = "Other", scams: [ScamWarning]) -> ScamVerdict {
        let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if !lower.isEmpty {
            let seen = words(lower)
            var best: (w: ScamWarning, score: Int)?
            for w in scams {
                let phrase = w.cues.contains { lower.contains($0.lowercased()) }
                let shared = words(([w.title] + w.cues).joined(separator: " ")).intersection(seen).count
                guard phrase || shared >= 2 else { continue }
                let score = (phrase ? 10 : 0) + shared
                if best == nil || score > best!.score { best = (w, score) }   // first one wins a tie, like the web's stable sort
            }
            if let w = best?.w { return found(w, seen: text) }
        }
        return ScamVerdict(level: .unknown, why: "", whatToDo: tip[kind] ?? tip["Other"]!, saferOption: "", warning: nil, seen: text)
    }

    // The line under a verdict saying where the warning comes from.
    static func origin(_ w: ScamWarning, city: String) -> String {
        if w.fromMemory { return "From what AI knows about \(city). Not checked against reports." }
        return "From reports saved for \(city)\(w.reports > 0 ? " · \(w.reports) reports" : "")"
    }

    private static func found(_ w: ScamWarning, seen: String) -> ScamVerdict {
        ScamVerdict(level: w.level == "Avoid" ? .walk : .careful,
                    why: w.whatHappens.isEmpty ? "\(w.title), reported in \(w.where)." : w.whatHappens,
                    whatToDo: w.whatToDo, saferOption: w.saferOption, warning: w, seen: seen)
    }

    private static let stop: Set<String> = ["the", "you", "your", "for", "and", "with", "only", "this", "that", "are", "from", "not", "after", "before", "please", "thank", "than", "get", "its", "our"]

    // Words of 3+ letters, digits or %, without the common ones (web `words`).
    static func words(_ s: String) -> Set<String> {
        let parts = s.lowercased().split { !($0.isLetter || $0.isNumber || $0 == "%") }
        return Set(parts.map(String.init).filter { $0.count >= 3 && !stop.contains($0) })
    }

    static func slug(_ s: String) -> String {
        let parts = s.lowercased().split { !(("a"..."z").contains($0) || ("0"..."9").contains($0)) }
        return String(parts.joined(separator: "-").prefix(60))
    }

    // MARK: Built-in lists (web/js/scams.js scamPacks)

    static let rio: [ScamWarning] = [
        ScamWarning(id: "street-money-changers", title: "Street money changers", kind: "Money", level: "Avoid",
                    signs: ["cambio offered on the street", "better rate than the banks", "counting notes fast"],
                    where: "Copacabana and Centro sidewalks",
                    whatToDo: "Change money at a bank or an official casa de câmbio, or use an ATM inside a bank.", reports: 3,
                    sources: ["https://www.reddit.com/r/travel/search/?q=rio+money+exchange"]),
        ScamWarning(id: "unofficial-airport-taxis", title: "Unofficial airport taxis", kind: "Taxi", level: "Careful",
                    signs: ["driver approaches you inside the terminal", "no meter", "price given only after you get in"],
                    where: "Galeão airport arrivals",
                    whatToDo: "Use the official taxi desk or a ride app, and agree the price before you go.", reports: 3,
                    sources: ["https://www.reddit.com/r/rio/search/?q=airport+taxi"]),
        ScamWarning(id: "card-machine-overcharge", title: "Card machine overcharge at beach kiosks", kind: "Shop", level: "Avoid",
                    signs: ["card machine turned away from you", "screen covered", "asked to type the PIN twice"],
                    where: "Copacabana and Ipanema beach kiosks",
                    whatToDo: "Read the amount on the screen before you pay, or pay in cash.", reports: 4,
                    sources: ["https://www.reddit.com/r/rio/search/?q=card+machine"]),
        ScamWarning(id: "free-bracelet", title: "\"Free\" bracelet, then a demand for money", kind: "Other", level: "Careful",
                    signs: ["ties a bracelet on your wrist", "free gift", "asks for money after"],
                    where: "Lapa steps and beach promenades",
                    whatToDo: "Keep your hands to yourself, say \"Não, obrigado\" and keep walking.", saferOption: "5º DP police station", reports: 2,
                    sources: ["https://www.reddit.com/r/solotravel/search/?q=rio+bracelet"]),
    ]

    static let bucharest: [ScamWarning] = [
        ScamWarning(id: "zero-commission-exchange", title: "Exchange offices with \"0% commission\" signs", kind: "Money", level: "Avoid",
                    signs: ["0% commission", "big sell rate, small buy rate", "rate shown only for large amounts"],
                    where: "Old Town (Lipscani) and around Piața Unirii",
                    whatToDo: "Use a bank ATM and decline the conversion the machine offers.", saferOption: "a BCR bank ATM on Bd. Regina Elisabeta", reports: 3,
                    sources: ["https://www.reddit.com/r/Romania/search/?q=exchange+office", "https://www.reddit.com/r/travel/search/?q=bucharest+exchange"]),
    ]
}
