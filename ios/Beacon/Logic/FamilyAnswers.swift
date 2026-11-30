import Foundation

// PURE LOGIC: what Beacon answers when a trusted person asks "How is she?", and when it saves her latest
// update for the family link. The same rules and words as the web app (web/js/checkin.js and the trail in
// web/live/js/answering.js). The facts come from her phone; nothing here touches the network.

// One point of where she's been, kept on this phone only. `t` is milliseconds since 1970.
struct TrailPoint: Codable, Equatable, Sendable {
    var lat: Double
    var lng: Double
    var t: Millis

    var point: GeoPoint { GeoPoint(lat: lat, lng: lng) }
}

// facts for answerText: { name, near, minutesAgo, walkedKm, plan, inDanger, at }
struct AnswerFacts: Equatable, Sendable {
    struct Plan: Equatable, Sendable { var place: String; var minutesLeft: Int; var home: String }
    var name: String
    var near: String?
    var minutesAgo: Int?
    var walkedKm: Double = 0
    var plan: Plan? = nil
    var inDanger: Bool = false
    var at: TrailPoint? = nil
}

enum FamilyAnswers {
    static let hour: Millis = 3_600_000
    static let day: Millis = 86_400_000

    // Where she's been: a point every 2 minutes or every 30 m, kept for 24 hours. Returns the new trail,
    // or nil when this point isn't worth keeping.
    static func record(_ at: GeoPoint, into trail: [TrailPoint], now: Millis) -> [TrailPoint]? {
        if let last = trail.last, now - last.t < 120_000, last.point.meters(to: at) < 30 { return nil }
        return trail.filter { now - $0.t < day } + [TrailPoint(lat: at.lat, lng: at.lng, t: now)]
    }

    // Kilometres walked in the last hour, to one decimal; 0 under 200 m.
    static func walkedKm(_ trail: [TrailPoint], now: Millis) -> Double {
        let lastHour = trail.filter { now - $0.t < hour }
        var km = 0.0
        for i in lastHour.indices.dropFirst() { km += lastHour[i - 1].point.meters(to: lastHour[i].point) / 1000 }
        return km >= 0.2 ? (km * 10).rounded() / 10 : 0
    }

    private static func ago(_ m: Int) -> String {
        m <= 1 ? "just now" : m < 60 ? "\(m) min ago" : "\(Int((Double(m) / 60).rounded())) h ago"
    }

    private static func km(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : Fixed.format("%.1f", v)
    }

    static func answerText(_ f: AnswerFacts) -> String {
        guard let near = f.near, let minutesAgo = f.minutesAgo else {
            return "Beacon doesn't know where \(f.name) is right now. Her phone has no recent location."
        }
        var lines = ["\(f.name) was near \(near) \(ago(minutesAgo))."]
        if f.walkedKm > 0 { lines.append("She walked \(km(f.walkedKm)) km in the last hour.") }
        if let plan = f.plan { lines.append("She's on her way back from \(plan.place), about \(plan.minutesLeft) min from \(plan.home).") }
        lines.append(f.inDanger ? "In an area to avoid at night." : "Not in a dangerous area.")
        return lines.joined(separator: " ")
    }

    static func answerPrompt(_ f: AnswerFacts) -> String {
        """
        Write one short, calm message (max 40 words) for \(f.name)'s family about where she is. Use only the facts below; add nothing, no advice, no guesses. Copy places exactly.
        FACTS
        \(answerText(f))
        """
    }

    enum Verdict: Equatable, Sendable { case answer, tooOld, tooOften }

    // Whether a question gets her location: at most once every 5 minutes per person, and never for a question
    // older than an hour (it would be answered with today's position long after it was asked).
    static func decide(askedAtMillis: Millis?, viewerUid: String, now: Millis, lastByViewer: [String: Millis]) -> Verdict {
        if now - (askedAtMillis ?? 0) > hour { return .tooOld }
        if let last = lastByViewer[viewerUid], now - last < 5 * 60_000 { return .tooOften }
        return .answer
    }

    // The words for the three verdicts, and for "paused". nil = answer with her facts.
    static func refusal(_ verdict: Verdict, paused: Bool, name: String) -> String? {
        if paused { return "\(name) has paused check-ins for now." }
        switch verdict {
        case .tooOld: return "This question is more than an hour old. Ask again to see where \(name) is now."
        case .tooOften: return "You asked a few minutes ago. Beacon answers with a new location every 5 minutes."
        case .answer: return nil
        }
    }

    // The update her phone saves (locked) every few minutes, for when nobody can reach her phone: the plain
    // answer (no AI), her last position, and the last hour of her trail as [lat, lng, time]. Positions rounded
    // to about 1 m, at most about 100 points (and always the last), so the lock stays under 20,000 characters.
    struct SavedUpdate: Equatable, Sendable {
        var text: String
        var at: TrailPoint?
        var trail: [TrailPoint]
        var savedAt: Millis

        // The JSON the family page reads (web/js/checkin.js savedUpdate).
        var json: [String: Any] {
            [
                "text": text,
                "at": at.map { ["lat": $0.lat, "lng": $0.lng, "t": $0.t] as [String: Any] } ?? NSNull(),
                "trail": trail.map { [$0.lat, $0.lng, $0.t] as [Any] },
                "savedAt": savedAt,
            ]
        }
    }

    private static func r5(_ x: Double) -> Double { (x * 1e5).rounded() / 1e5 }

    static func savedUpdate(_ facts: AnswerFacts, trail points: [TrailPoint], now: Millis) -> SavedUpdate {
        let at = facts.at.map { TrailPoint(lat: r5($0.lat), lng: r5($0.lng), t: $0.t) }
        let lastHour = points.filter { now - $0.t < hour }
        let step = max(1, Int((Double(lastHour.count) / 100).rounded(.up)))
        let thinned = lastHour.enumerated().filter { $0.offset % step == 0 || $0.offset == lastHour.count - 1 }
            .map { TrailPoint(lat: r5($0.element.lat), lng: r5($0.element.lng), t: $0.element.t) }
        // No "just now" in the text: the page says when it's from (the time of her last position).
        var plain = facts
        if plain.minutesAgo != nil { plain.minutesAgo = 0 }
        let text = answerText(plain).replacingOccurrences(of: " just now.", with: ".")
        return SavedUpdate(text: text, at: at, trail: thinned, savedAt: now)
    }

    // Save every 5 minutes, or 2 minutes after the last save when there's a new point on her trail.
    static func shouldSave(now: Millis, lastSavedAt: Millis, lastPointAt: Millis?) -> Bool {
        now - lastSavedAt >= 5 * 60_000 || (now - lastSavedAt >= 2 * 60_000 && lastPointAt.map { $0 > lastSavedAt } == true)
    }
}

// PURE LOGIC: when Beacon alerts her trusted people by itself (no tap). The same rules as web/js/alerts.js.
enum FamilyAlertRules {
    // The areas that may alert her people by themselves: the pack's "Avoid" zones (a person reviewed them),
    // only while they are risky. Returns the zones she is inside now, and the ones to alert about:
    // walked into since the last fix, and not alerted about in the last hour. lastAlerted is updated.
    static func dangerAlerts(at: GeoPoint, zones: [SafetyZone], hour: Int, wasInside: Set<String>,
                             lastAlerted: inout [String: Millis], now: Millis) -> (inside: Set<String>, alert: [SafetyZone]) {
        let insideNow = zones.filter { $0.level == .avoid && ZoneChecker.isRisky($0, hour: hour) && ZoneChecker.isInside(at, polygon: $0.polygon) }
        let entered = insideNow.filter { !wasInside.contains($0.name) }
        let alert = entered.filter { now - (lastAlerted[$0.name] ?? 0) >= FamilyAnswers.hour }
        for zone in alert { lastAlerted[zone.name] = now }
        return (Set(insideNow.map(\.name)), alert)
    }

    // Minutes she has stayed within radiusM of her last saved position. 0 when that position is older than
    // 4 minutes (the GPS stopped), so a phone left in a bag doesn't look like her standing still.
    static func stoppedMinutes(_ trail: [TrailPoint], now: Millis, radiusM: Double = 40) -> Int {
        guard let last = trail.last, now - last.t <= 4 * 60_000 else { return 0 }
        var since = last.t
        for p in trail.dropLast().reversed() {
            if p.point.meters(to: last.point) > radiusM { break }
            since = p.t
        }
        return Int((now - since) / 60_000)
    }

    // A trip she saved: where she went, and home. (On iOS: a Safe Walk back to her hotel, CityService.wayBack.)
    struct WayBack: Equatable, Sendable { var place: GeoPoint; var home: GeoPoint; var savedAt: Millis }

    // Only on the way back of a trip saved in the last 12 hours, away from the place she went to and from home.
    static func shouldAlertStill(trip: WayBack?, at: GeoPoint, minutes: Int, now: Millis, alertedThisStop: Bool) -> Bool {
        guard let trip, !alertedThisStop, minutes >= 5, now - trip.savedAt <= 12 * FamilyAnswers.hour else { return false }
        return at.meters(to: trip.place) > 150 && at.meters(to: trip.home) > 100
    }
}
