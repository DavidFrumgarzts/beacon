import Foundation

// Another city's areas to avoid at night, asked for in Ask Beacon before booking a hotel there
// ("Show me the dangerous areas in Lisbon"). PURE LOGIC, no network: which city a question names, reading the
// map search's and the researchAreas function's answers, which areas count as that city's, and the wording.
// Port of the website: cityAsked (web/js/arearesearch.js), seen (web/js/areas.js), findCity
// (web/live/js/areasearch.js) and lookAreas plus the chat and Home wording (web/live/js/app.js).
// Services/CityLookup.swift does the two network calls. Tested in AreaLookupTests.

// One area to avoid, as the researchAreas function returns it. `ring` is [[lat, lng], ...].
struct ResearchedArea: Equatable, Sendable {
    struct Source: Equatable, Sendable {
        var url: String
        var site: String
    }

    var name: String
    var why = ""
    var fromHour = 0
    var toHour = 24
    var ring: [[Double]]
    var sources: [Source] = []
}

// A city found on the map by its name.
struct FoundCity: Equatable, Sendable {
    var name: String
    var country: String
    var at: GeoPoint
}

// A city she asked to look at, with its areas: what Home shows instead of where she is.
struct CityLook: Equatable, Sendable {
    var name: String
    var country: String
    var at: GeoPoint
    var areas: [ResearchedArea]
}

enum AreaLookup {
    // ---- Which city a question names ----
    private static let aboutAreas = #"danger|unsafe|safe|avoid|red (zone|area)|sketchy|bad (area|neighbou?rhood|part)|\bareas?\b|neighbou?rhoods?|where (not )?to stay|hotel"#
    private static let notAPlace = #"^(a|an|the|my|this|that|it|here|there|town|me|us|general|an? emergency)\b"#

    // "Show me the dangerous areas in Lisbon", "is Naples safe?", "where not to stay in Rome": the city she names,
    // or nil when the question isn't about another place's areas.
    static func cityAsked(_ text: String) -> String? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        t = replace(#"[?.!]+$"#, in: t)
        t = replace(#"\s+(on|in) (the|a) map$"#, in: t, anyCase: true)
        t = replace(#"\s+(at night|tonight|now|please)$"#, in: t, anyCase: true)
        guard matches(aboutAreas, t) else { return nil }
        let found = group(#"^.*\b(?:in|of|for|around|near)\s+([\p{L}][\p{L}\s.'-]{1,40})$"#, in: t, anyCase: false)
            ?? group(#"^(?:is|are)\s+([\p{L}][\p{L}\s.'-]{1,40}?)\s+(?:safe|dangerous|unsafe)\b"#, in: t, anyCase: true)
        guard let found else { return nil }
        let name = replace(#"^(the city of|downtown|central)\s+"#, in: found.trimmingCharacters(in: .whitespacesAndNewlines), anyCase: true)
        if name.isEmpty || matches(aboutAreas, name) || matches(notAPlace, name) { return nil }
        return name
    }

    // ---- The map search's answer (OpenStreetMap Nominatim, format jsonv2 with address details) ----
    private static let cityKinds: Set<String> = ["city", "town", "village", "municipality", "borough", "suburb", "administrative"]

    // The first result, when it is a city, town or village in a country; otherwise nil.
    static func city(fromSearch data: Data) -> FoundCity? {
        guard let hit = (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]])?.first,
              let address = hit["address"] as? [String: Any],
              let country = address["country"] as? String, !country.isEmpty else { return nil }
        let kind = [hit["addresstype"], hit["type"]].compactMap { $0 as? String }.first { !$0.isEmpty } ?? ""
        guard cityKinds.contains(kind) else { return nil }
        let names = [address["city"], address["town"], address["village"], address["municipality"], hit["name"]]
        guard let name = names.compactMap({ $0 as? String }).first(where: { !$0.isEmpty }),
              let lat = number(hit["lat"]), let lng = number(hit["lon"]) else { return nil }
        return FoundCity(name: name, country: country, at: GeoPoint(lat: lat, lng: lng))
    }

    // ---- The researchAreas function's answer: { areas: [...], partial, cached } ----
    // nil when it isn't the expected shape (then Ask Beacon answers as usual). An area with no name or no
    // shape is left out, never guessed.
    static func areas(fromAnswer data: Any?) -> [ResearchedArea]? {
        guard let list = (data as? [String: Any])?["areas"] as? [Any] else { return nil }
        return list.compactMap { item -> ResearchedArea? in
            guard let a = item as? [String: Any], let name = a["name"] as? String, !name.isEmpty,
                  let rawRing = a["ring"] as? [Any] else { return nil }
            let ring = rawRing.compactMap { point -> [Double]? in
                guard let p = point as? [Any], p.count >= 2, let lat = number(p[0]), let lng = number(p[1]) else { return nil }
                return [lat, lng]
            }
            guard ring.count >= 3, ring.count == rawRing.count else { return nil }
            let sources = (a["sources"] as? [Any] ?? []).compactMap { s -> ResearchedArea.Source? in
                guard let s = s as? [String: Any], let url = s["url"] as? String, url.hasPrefix("https://") else { return nil }
                return ResearchedArea.Source(url: url, site: (s["site"] as? String) ?? "")
            }
            return ResearchedArea(name: name, why: (a["why"] as? String) ?? "", fromHour: number(a["fromHour"]).map { Int($0) } ?? 0,
                                  toHour: number(a["toHour"]).map { Int($0) } ?? 24, ring: ring, sources: sources)
        }
    }

    // ---- Shapes ----
    // A street corner or one address comes back from the map search as a shape a few metres wide: too small to
    // see on the map. Anything under 100 m across becomes an eight-sided area 120 m around its middle.
    static func seen(_ ring: [[Double]]) -> [[Double]] {
        guard !ring.isEmpty else { return ring }
        let n = Double(ring.count)
        let lat = ring.reduce(0) { $0 + $1[0] } / n, lng = ring.reduce(0) { $0 + $1[1] } / n
        let middle = GeoPoint(lat: lat, lng: lng)
        if ring.map({ middle.meters(to: GeoPoint(lat: $0[0], lng: $0[1])) }).max()! >= 50 { return ring }
        let dLat = 120 / 110_540.0, dLng = 120 / (111_320 * cos(lat * .pi / 180))
        return (0..<8).map { i in
            let t = Double(i) * .pi / 4
            return [round6(lat + dLat * cos(t)), round6(lng + dLng * sin(t))]
        }
    }

    // The areas of a city she is only looking at: drawn big enough to see, and only the ones within 20 km of
    // the city (a name the map search put in another town stays out).
    static func near(_ areas: [ResearchedArea], center: GeoPoint) -> [ResearchedArea] {
        areas.map { area in var a = area; a.ring = seen(area.ring); return a }
            .filter { center.meters(to: GeoPoint(lat: $0.ring[0][0], lng: $0.ring[0][1])) < 20_000 }
    }

    // ---- Wording (the website's, word for word) ----
    static func waiting(_ city: String) -> String {
        "Looking up areas to avoid in \(city). The first time for a city, this can take a minute…"
    }

    static func answer(_ look: CityLook) -> String {
        let n = look.areas.count
        guard n > 0 else {
            return "I found no areas to avoid named for \(look.name), \(look.country) in travel advice or reports. That doesn't mean everywhere there is safe: ask your hotel which streets to skip at night."
        }
        let names = look.areas.prefix(6).map(\.name).joined(separator: "; ") + (n > 6 ? "; and more" : "")
        return "\(n) \(n == 1 ? "area" : "areas") to avoid at night in \(look.name), \(look.country): \(names). From travel advice and local reports; open the map to see where they are."
    }

    static func showLabel(_ look: CityLook) -> String { "Show \(look.name) on the map" }

    // The card on Home while she looks at that city.
    static func cardTitle(_ look: CityLook) -> String {
        let n = look.areas.count
        return "\(look.name): \(n == 0 ? "no" : String(n)) \(n == 1 ? "area" : "areas") to avoid at night"
    }

    static func cardNote(_ look: CityLook) -> String {
        look.areas.isEmpty ? "None named in travel advice or reports. That doesn't mean everywhere is safe." : "Tap a red area to see why and where it comes from."
    }

    // What a tap on an area shows under its name: why, and the sites it comes from.
    static func detail(_ area: ResearchedArea) -> String {
        let sites = area.sources.map { $0.site.isEmpty ? (URL(string: $0.url)?.host ?? "") : $0.site }.filter { !$0.isEmpty }
        var seenSites: [String] = []
        for site in sites where !seenSites.contains(site) { seenSites.append(site) }
        return ([area.why] + (seenSites.isEmpty ? [] : ["Reported online: \(seenSites.joined(separator: ", "))"])).filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    // ---- Small helpers ----
    private static func round6(_ x: Double) -> Double { (x * 1_000_000).rounded() / 1_000_000 }

    // JSON numbers, and numbers sent as text ("38.7077").
    private static func number(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return Double(s) }
        return nil
    }

    private static func regex(_ pattern: String, anyCase: Bool) -> NSRegularExpression {
        // The patterns are fixed text in this file, so this cannot fail.
        try! NSRegularExpression(pattern: pattern, options: anyCase ? [.caseInsensitive] : [])
    }

    private static func matches(_ pattern: String, _ text: String) -> Bool {
        regex(pattern, anyCase: true).firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func replace(_ pattern: String, in text: String, anyCase: Bool = false) -> String {
        let re = regex(pattern, anyCase: anyCase)
        guard let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let range = Range(m.range, in: text) else { return text }
        return text.replacingCharacters(in: range, with: "")
    }

    private static func group(_ pattern: String, in text: String, anyCase: Bool) -> String? {
        guard let m = regex(pattern, anyCase: anyCase).firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }
}
