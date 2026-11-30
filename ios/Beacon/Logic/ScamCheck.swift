import Foundation

// The scam check's rules: which scam saved for her city (CityScams, CityScamStore) a photo, or her words, shows.
// A port of web/js/scams.js and web/js/cityscams.js. The AI only picks WHICH saved scam a photo shows (or none);
// the verdict is that scam's saved level, never the AI's opinion. With no AI, her words are matched against the
// saved signs (plain rules), and words alone never say "looks fair".

// What the check says. `walk` / `careful` come from a matched scam's level; `unknown` = no saved scam matches.
struct ScamVerdict: Equatable, Sendable {
    enum Level: String, Sendable { case walk, careful, unknown }
    var level: Level
    var why: String
    var whatToDo: String
    var saferOption: String
    var warning: Scam?
    var seen: String = ""               // what the AI says is in the photo, or what she typed
}

enum ScamCheck {
    // What to do when nothing saved matches, by kind (web TIP).
    static let tip: [String: String] = [
        "Money": "Use a bank ATM and decline the conversion it offers.",
        "Taxi": "Use the official taxi desk or a ride app, and agree the price first.",
        "Tour": "Agree the full price before you start.",
        "Shop": "Check the amount on the card machine before you pay.",
        "Ticket": "Buy tickets only at the official counter.",
        "Other": "If someone insists, say no and keep walking.",
    ]

    // MARK: The photo check (AI picks which saved scam, or none)

    static func matchPrompt(city: String, scams: [Scam]) -> String {
        let list = scams.map { "\($0.id): \($0.title) — looks like: \($0.looksLike.joined(separator: "; "))" }.joined(separator: "\n")
        return """
        A traveler in \(city) took this photo and wants to know if it's a scam. Compare it ONLY with this list of scams reported in \(city):
        \(list)
        Pick the one item the photo clearly shows, or "none" if it shows none of them. Don't guess from a weak resemblance.
        Return ONLY JSON: {"match":"<id or none>","seen":"what is in the photo, max 15 words","kind":"Money|Taxi|Tour|Shop|Ticket|Other"}
        """
    }

    struct Match: Equatable, Sendable {
        var warning: Scam?
        var seen: String
        var kind: String
    }

    // The model's answer -> which saved scam (or none), or nil when the answer isn't readable JSON.
    static func readMatch(_ text: String, scams: [Scam]) -> Match? {
        guard let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close,
              let object = try? JSONSerialization.jsonObject(with: Data(text[open...close].utf8)) as? [String: Any],
              let match = object["match"] as? String else { return nil }
        let seen = ((object["seen"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let kind = object["kind"] as? String ?? ""
        return Match(warning: scams.first { $0.id == match }, seen: String(seen.prefix(120)), kind: CityScams.kinds.contains(kind) ? kind : "Other")
    }

    static func verdict(for m: Match) -> ScamVerdict {
        guard let w = m.warning else {
            return ScamVerdict(level: .unknown, why: "", whatToDo: tip[m.kind] ?? tip["Other"]!, saferOption: "", warning: nil, seen: m.seen)
        }
        return found(w, seen: m.seen)
    }

    // MARK: Plain rules (no AI): her words against the saved signs

    static func judge(text: String, kind: String = "Other", scams: [Scam]) -> ScamVerdict {
        let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if !lower.isEmpty {
            let seen = words(lower)
            var best: (w: Scam, score: Int)?
            for w in scams {
                let phrase = w.looksLike.contains { lower.contains($0.lowercased()) }
                let shared = words(([w.title] + w.looksLike).joined(separator: " ")).intersection(seen).count
                guard phrase || shared >= 2 else { continue }
                let score = (phrase ? 10 : 0) + shared
                if best == nil || score > best!.score { best = (w, score) }   // first one wins a tie, like the web's stable sort
            }
            if let w = best?.w { return found(w, seen: text) }
        }
        return ScamVerdict(level: .unknown, why: "", whatToDo: tip[kind] ?? tip["Other"]!, saferOption: "", warning: nil, seen: text)
    }

    private static func found(_ w: Scam, seen: String) -> ScamVerdict {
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
}
