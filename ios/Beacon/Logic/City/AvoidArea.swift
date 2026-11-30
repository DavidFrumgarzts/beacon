import Foundation

// An area to avoid at night, from one of four places (`origin`, the same words as the web app):
//   "Beacon's list"   the saved pack's red zones (written and reviewed by the team; the Rio demo)
//   "Reported online" researched for her city by the researchAreas Cloud Function, every area backed by a quote
//   "Police data"     where official crime reports cluster (Hotspots.swift): drawn and walked around, never alerts
//   "Marked by you"   (web only for now)
// Rings are [[lat, lng], ...]. Police zones have one square ring per busy cell; the others have one ring.
struct AvoidArea: Codable, Equatable, Sendable, Identifiable {
    struct Source: Codable, Equatable, Sendable {
        var url: String
        var site: String = ""
        var type: String = ""       // "official" | "traveler"
        var quote: String = ""
    }

    var id: String
    var name: String
    var why: String
    var origin: String
    var rings: [[[Double]]]
    var fromHour: Int = 21
    var toHour: Int = 5
    var sources: [Source] = []
    var official: Bool = false
    // Police data only
    var count: Int = 0
    var center: [Double] = []
    var period: String = ""
    var licence: String = ""
    // The pack's yellow "Careful" zones open the same sheet, in amber.
    var careful: Bool = false

    static let beaconsList = "Beacon's list", reportedOnline = "Reported online", policeData = "Police data", markedByYou = "Marked by you"

    var isPolice: Bool { origin == Self.policeData }
    var points: [[Double]] { rings.flatMap { $0 } }

    // The middle of all its points, for the label on the map.
    var middle: GeoPoint {
        if center.count == 2 { return GeoPoint(lat: center[0], lng: center[1]) }
        let p = points, n = Double(max(1, p.count))
        return GeoPoint(lat: p.map { $0[0] }.reduce(0, +) / n, lng: p.map { $0[1] }.reduce(0, +) / n)
    }

    // Does it apply at this hour (0-23)? Hours can run past midnight (22 to 5). 0 to 24 = all day.
    func activeAt(_ hour: Int) -> Bool { AvoidArea.activeAt(from: fromHour, to: toHour, hour: hour) }

    static func activeAt(from a: Int, to b: Int, hour: Int) -> Bool {
        if a == b || (a == 0 && b == 24) { return true }
        return a < b ? hour >= a && hour < b : hour >= a || hour < b
    }

    // "11 pm to 5 am", or "All day".
    var hoursText: String {
        if fromHour == toHour || (fromHour == 0 && toHour == 24) { return "All day" }
        return "\(Self.clock(fromHour)) to \(Self.clock(toHour))"
    }

    static func clock(_ h: Int) -> String {
        switch h % 24 { case 0: "midnight"; case 12: "noon"; case let x where x < 12: "\(x) am"; case let x: "\(x - 12) pm" }
    }

    // The pack's red zones ("Avoid" level) are Beacon's list.
    init(zone: SafetyZone) {
        id = "pack-" + zone.name
        name = zone.name
        why = zone.reasons.joined(separator: ". ") + (zone.reasons.isEmpty ? "" : ".")
        origin = Self.beaconsList
        rings = [zone.polygon]
        fromHour = zone.riskyFromHour
        toHour = zone.riskyToHour
        official = true
        careful = zone.level != .avoid
    }

    init(id: String, name: String, why: String, origin: String, rings: [[[Double]]], fromHour: Int = 21, toHour: Int = 5,
         sources: [Source] = [], official: Bool = false, count: Int = 0, center: [Double] = [], period: String = "", licence: String = "") {
        self.id = id; self.name = name; self.why = why; self.origin = origin; self.rings = rings; self.fromHour = fromHour; self.toHour = toHour
        self.sources = sources; self.official = official; self.count = count; self.center = center; self.period = period; self.licence = licence
    }

    // The areas as plain lines for Ask Beacon, nearest first (web/js/areas.js areaLines): "Name: you are inside it
    // now" or how far its nearest corner is. With no position, names only.
    static func lines(_ areas: [AvoidArea], at: GeoPoint?, max: Int = 6) -> [String] {
        let far = { (m: Double) in m < 1000 ? "\(Int((m / 10).rounded()) * 10) m" : Fixed.format("%.1f km", m / 1000) }
        return areas.map { a -> (name: String, in: Bool, m: Double) in
            guard let at else { return (a.name, false, 0) }
            let p = [at.lat, at.lng]
            return (a.name, a.rings.contains { WalkRouter.inside(p, $0) }, a.points.map { WalkRouter.meters(p, $0) }.min() ?? 0)
        }
        .enumerated().sorted { l, r in l.element.in != r.element.in ? l.element.in : l.element.m != r.element.m ? l.element.m < r.element.m : l.offset < r.offset }
        .prefix(max)
        .map { _, a in a.in ? "\(a.name): you are inside it now" : at == nil ? a.name : "\(a.name): \(far(a.m)) away" }
    }

    // Researched areas, exactly as the researchAreas function answers them ({name, why, fromHour, toHour, sources, official, ring}).
    static func researched(_ raw: [[String: Any]]) -> [AvoidArea] {
        raw.compactMap { a in
            guard let name = a["name"] as? String, let ring = a["ring"] as? [[Double]], ring.count >= 3 else { return nil }
            let sources = (a["sources"] as? [[String: Any]] ?? []).compactMap { s -> Source? in
                guard let url = s["url"] as? String else { return nil }
                return Source(url: url, site: s["site"] as? String ?? "", type: s["type"] as? String ?? "", quote: s["quote"] as? String ?? "")
            }
            return AvoidArea(id: a["id"] as? String ?? name, name: name, why: a["why"] as? String ?? "", origin: reportedOnline, rings: [ring],
                             fromHour: (a["fromHour"] as? NSNumber)?.intValue ?? 21, toHour: (a["toHour"] as? NSNumber)?.intValue ?? 5,
                             sources: sources, official: a["official"] as? Bool ?? false)
        }
    }
}

// PURE LOGIC: when Beacon may alert by itself (web/js/alerts.js). Only the team's reviewed list, her own marks,
// and researched areas with an official source behind them. Never red zones from police data or "quiet after
// dark" notes: an alert alarms her family, so it needs a person's or an official judgement behind it.
enum AreaAlerts {
    static func textable(_ areas: [AvoidArea]) -> [AvoidArea] {
        areas.filter { [AvoidArea.beaconsList, AvoidArea.markedByYou].contains($0.origin) || ($0.origin == AvoidArea.reportedOnline && $0.official) }
    }

    // Which textable areas she just walked into (not in `wasInside`, not alerted in the last hour).
    // `lastAlerted` (key -> millis) is updated for the ones returned.
    static func dangerAlerts(at: GeoPoint, areas: [AvoidArea], wasInside: Set<String>, lastAlerted: inout [String: Millis], now: Millis) -> (inside: Set<String>, alert: [AvoidArea]) {
        let inside = textable(areas).filter { a in a.rings.contains { ZoneChecker.isInside(at, polygon: $0) } }
        let entered = inside.filter { !wasInside.contains($0.id) && now - (lastAlerted[$0.id] ?? 0) >= 3_600_000 }
        for a in entered { lastAlerted[a.id] = now }
        return (Set(inside.map(\.id)), entered)
    }

    // Researched areas that may warn her, as zones for the existing red-zone banner and buzz (Home).
    static func warningZones(_ areas: [AvoidArea]) -> [SafetyZone] {
        textable(areas).filter { $0.origin == AvoidArea.reportedOnline }.compactMap { a in
            guard let ring = a.rings.first else { return nil }
            return SafetyZone(name: a.name, level: .avoid, polygon: ring, riskyFromHour: a.fromHour, riskyToHour: a.toHour, reasons: a.why.isEmpty ? [] : [a.why])
        }
    }
}

// PURE LOGIC: when to ask the researchAreas function again for a city (web/js/arearesearch.js).
// Every 14 days per city, online only; after a failed try (or a partial answer), wait an hour.
enum AreaResearch {
    static let day: Double = 86_400_000
    // Bumped when the server learns a new source, so every phone asks again (same number as the web app).
    static let version = 5

    struct Saved: Codable, Equatable, Sendable {
        var v: Int = AreaResearch.version
        var savedAt: Double = 0
        var triedAt: Double = 0
        var areas: [AvoidArea] = []
    }

    static func needsResearch(_ saved: Saved?, now: Double, online: Bool) -> Bool {
        guard online else { return false }
        if let t = saved?.triedAt, t > 0, now - t < 3_600_000 { return false }
        guard let s = saved?.savedAt, s > 0 else { return true }
        return now - s > 14 * day
    }

    // What to keep after an answer. A partial answer (Google Search didn't run) is shown but not kept for
    // 14 days: savedAt stays as it was, so it is asked again in an hour.
    static func afterAnswer(_ saved: Saved?, areas: [AvoidArea], partial: Bool, now: Double) -> Saved {
        Saved(v: version, savedAt: partial ? saved?.savedAt ?? 0 : now, triedAt: now, areas: !areas.isEmpty || !partial ? areas : saved?.areas ?? [])
    }

    static func key(_ city: String) -> String {
        "beacon.areas." + city.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
    }
}
