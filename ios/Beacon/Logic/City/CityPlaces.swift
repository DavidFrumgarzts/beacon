import Foundation

// PURE LOGIC: which city she is in, and the real places to get help around her (police, hospitals,
// pharmacies from OpenStreetMap). The iOS twin of web/live/js/city.js and web/live/js/places.js;
// Services/City/CityService.swift fetches and saves. Data © OpenStreetMap contributors (ODbL).
enum CityPlaces {
    static let newYork = GeoPoint(lat: 40.758, lng: -73.9855)
    // Saved places further than this aren't "near you": they are from the last city.
    static let far = 50_000.0
    // The saved city is kept until she has moved this far (then Nominatim is asked again).
    static let sameCityMeters = 20_000.0
    // The saved places cover this far around where they were fetched.
    static let placesCoverMeters = 1_500.0

    // "Município do Rio de Janeiro" -> "Rio de Janeiro" (same rule as web/js/trip.js cleanCity).
    static func cleanCity(_ name: String) -> String {
        var s = name
        s = s.replacingOccurrences(of: #"\s+(Municipal Corporation|Municipal Council|Municipality|Metropolitan (Municipality|Area|City)|City Council|Nagar Nigam)$"#, with: "", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: #"^(Município de|Município do|Municipio de|Municipality of|City of)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
        return s.trimmingCharacters(in: .whitespaces)
    }

    // Nominatim's reverse "address" -> the city name, or "" when it names none. All five boroughs are New York.
    static func cityName(address: [String: String], at: GeoPoint) -> String {
        let raw = ["city", "town", "village", "municipality", "county", "state"].lazy.compactMap { address[$0] }.first { !$0.isEmpty } ?? ""
        if at.meters(to: newYork) < 50_000 && address["country_code"] == "us" { return "New York" }
        return cleanCity(raw)
    }

    static func reverseURL(_ at: GeoPoint) -> URL {
        URL(string: Fixed.format("https://nominatim.openstreetmap.org/reverse?format=jsonv2&zoom=10&accept-language=en&lat=%.6f&lon=%.6f", at.lat, at.lng))!
    }

    // One Overpass query: police, hospitals and pharmacies within 2.5 km.
    static func placesQuery(_ at: GeoPoint) -> String {
        Fixed.format(#"[out:json][timeout:20];(nwr["amenity"~"^(police|hospital|pharmacy)$"](around:2500,%.6f,%.6f););out center 300;"#, at.lat, at.lng)
    }

    // Overpass elements -> places. Pharmacies count as open all night only when tagged 24/7.
    static func places(from elements: [OsmElement]) -> [SafePlace] {
        elements.compactMap { e in
            guard let name = e.tags?["name"], !name.isEmpty, let kind = e.tags?["amenity"], ["police", "hospital", "pharmacy"].contains(kind),
                  let lat = e.lat ?? e.center?.lat, let lng = e.lon ?? e.center?.lon else { return nil }
            let hours = e.tags?["opening_hours"] ?? ""
            return SafePlace(name: name, kind: kind, lat: lat, lng: lng, open24h: kind != "pharmacy" || hours.contains("24/7"), note: hours)
        }
    }

    // One pin per real place: OpenStreetMap often has the same police station or hospital twice, up to ~100 m apart.
    static func oneEach(_ places: [SafePlace]) -> [SafePlace] {
        places.reduce(into: [SafePlace]()) { kept, x in
            if !kept.contains(where: { $0.kind == x.kind && $0.point.meters(to: x.point) < 150 }) { kept.append(x) }
        }
    }

    // Only the n closest of each kind (police, hospital, pharmacy), in their original order.
    static func nearestPerKind(_ places: [SafePlace], at: GeoPoint?, n: Int) -> [SafePlace] {
        guard let at else { return places }
        var byKind: [String: [String]] = [:]
        for x in places.sorted(by: { at.meters(to: $0.point) < at.meters(to: $1.point) }) where (byKind[x.kind]?.count ?? 0) < n {
            byKind[x.kind, default: []].append(key(x))
        }
        return places.filter { byKind[$0.kind]?.contains(key($0)) == true }
    }

    // The nearest open place to get help (never one from the city she left), or nil.
    static func nearest(_ places: [SafePlace], at: GeoPoint, kinds: [String] = ["police", "hospital", "pharmacy"]) -> SafePlace? {
        places.filter { kinds.contains($0.kind) && $0.open24h && at.meters(to: $0.point) < far }
            .min { at.meters(to: $0.point) < at.meters(to: $1.point) }
    }

    // The places to get help where she is: the pack's own and OpenStreetMap's, never ones from a city she left
    // (the Rio pack's hospital is no help in Chicago). OpenStreetMap's only when open 24 hours: their other
    // hours aren't read, so Beacon can't say they are open. With no position yet, the pack's.
    static func helpNear(pack: [SafePlace], found: [SafePlace], at: GeoPoint?) -> [SafePlace] {
        guard let at else { return pack }
        return oneEach(pack + found.filter(\.open24h)).filter { at.meters(to: $0.point) < far }
    }

    private static func key(_ p: SafePlace) -> String { "\(p.name)|\(p.lat)|\(p.lng)" }
}

// One OpenStreetMap element from Overpass: a place (lat/lon or center) or a street (geometry).
struct OsmElement: Decodable, Sendable {
    struct Point: Decodable, Sendable { var lat: Double; var lon: Double }
    var type: String?
    var lat: Double?
    var lon: Double?
    var center: Point?
    var tags: [String: String]?
    var geometry: [Point]?
}

struct OverpassReply: Decodable, Sendable { var elements: [OsmElement]; var remark: String? }

// The public Overpass servers are often busy; they are all asked at once.
enum Overpass {
    static let servers = ["https://overpass-api.de/api/interpreter", "https://maps.mail.ru/osm/tools/overpass/api/interpreter", "https://overpass.private.coffee/api/interpreter"]

    // Asks every server at once and returns the first good answer, or nil when none has one.
    static func firstAnswer(_ ask: @escaping @Sendable (String) async -> OverpassReply?) async -> [OsmElement]? {
        await withTaskGroup(of: OverpassReply?.self) { group in
            for server in servers { group.addTask { await ask(server) } }
            for await reply in group {
                // A server that ran out of time says so in "remark" and sends an empty list: not an answer.
                guard let reply, reply.remark == nil || !reply.elements.isEmpty else { continue }
                group.cancelAll()
                return reply.elements
            }
            return nil
        }
    }
}
