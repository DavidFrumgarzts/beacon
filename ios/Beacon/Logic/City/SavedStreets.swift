import Foundation

// PURE LOGIC: streets saved on the phone while online, so Beacon's own router works with no connection.
// Which places need saving, which saved areas a walk can use, and the walk itself. Files: StreetStore.
// Street data © OpenStreetMap contributors (ODbL).
enum SavedStreets {
    struct Area: Codable, Equatable, Sendable {
        var id: String
        var box: [Double]       // [south, west, north, east]
        var savedAt: Double     // milliseconds
    }

    struct Found: Sendable {
        var graph: WalkRouter.Graph
        var safe: WalkRouter.Route
        var fastest: WalkRouter.Route?
    }

    static let radii = [2000.0, 1000.0]         // a big, dense city can be too much for the map servers: then the smaller one
    static let spare = 500.0                    // saved again before she walks out of it
    static let freshFor: Double = 30 * 86_400_000
    static let keepAreas = 6
    // Farther than this from the connected streets, a route would start or end somewhere else: there is none.
    static let maxSnap = 250.0

    static func box(around p: GeoPoint, radius: Double) -> [Double] { WalkRouter.boxFor([p.lat, p.lng], [p.lat, p.lng], marginM: radius) }

    // Is the point in the box, at least `spare` metres from its edges?
    static func covers(_ box: [Double], _ p: GeoPoint, spare: Double = 0) -> Bool {
        guard box.count == 4 else { return false }
        let dLat = spare / 111_320, dLng = spare / (111_320 * max(0.01, cos(p.lat * .pi / 180)))
        return p.lat >= box[0] + dLat && p.lat <= box[2] - dLat && p.lng >= box[1] + dLng && p.lng <= box[3] - dLng
    }

    // The first of these places (where she is, where she's staying) with no fresh streets around it.
    static func needed(_ places: [GeoPoint], areas: [Area], now: Double) -> GeoPoint? {
        places.first { p in !areas.contains { now - $0.savedAt < freshFor && covers($0.box, p, spare: spare) } }
    }

    // The saved areas for a walk, or nil when one of its ends isn't saved. Old streets are better than none.
    static func areas(from a: GeoPoint, to b: GeoPoint, in all: [Area]) -> [Area]? {
        guard all.contains(where: { covers($0.box, a) }), all.contains(where: { covers($0.box, b) }) else { return nil }
        let walk = [min(a.lat, b.lat), min(a.lng, b.lng), max(a.lat, b.lat), max(a.lng, b.lng)]
        return all.filter { $0.box[0] <= walk[2] && $0.box[2] >= walk[0] && $0.box[1] <= walk[3] && $0.box[3] >= walk[1] }
    }

    // What to delete once there are more than `keepAreas`: the oldest, but never the ones around `keep`.
    static func toDrop(_ all: [Area], keep: [GeoPoint]) -> [Area] {
        guard all.count > keepAreas else { return [] }
        let free = all.filter { a in !keep.contains { covers(a.box, $0) } }.sorted { $0.savedAt < $1.savedAt }
        return Array(free.prefix(all.count - keepAreas))
    }

    // Only what the router reads, about half the size.
    private static let tags: Set<String> = ["highway", "name", "ref", "lit", "service", "tunnel", "foot", "access", "leisure", "landuse"]
    static func slim(_ ways: [OsmElement]) -> [OsmElement] {
        ways.compactMap { w in
            guard let geometry = w.geometry, geometry.count >= 2 else { return nil }
            return OsmElement(tags: w.tags?.filter { tags.contains($0.key) }, geometry: geometry)
        }
    }

    // The ways with a point in the box: a short walk doesn't need the whole area's streets.
    static func near(_ ways: [OsmElement], box: [Double]) -> [OsmElement] {
        ways.filter { w in (w.geometry ?? []).contains { covers(box, GeoPoint(lat: $0.lat, lng: $0.lon)) } }
    }

    // The walk around `avoid` on these streets, or nil when they don't connect the two places. Never a guess: if an
    // end is far from the connected streets (two saved areas with a gap between them), there is no route.
    static func walk(_ ways: [OsmElement], from a: [Double], to b: [Double], avoid: [[[Double]]]) -> Found? {
        let g = WalkRouter.buildGraph(near(ways, box: WalkRouter.boxFor(a, b)), avoid: avoid)
        guard let ends = WalkRouter.onMainStreets(g, [a, b]),
              WalkRouter.meters(a, ends[0]) <= maxSnap, WalkRouter.meters(b, ends[1]) <= maxSnap,
              let safe = WalkRouter.route(g, from: ends[0], to: ends[1], mode: .safe), safe.path.count > 1 else { return nil }
        return Found(graph: g, safe: safe, fastest: WalkRouter.route(g, from: ends[0], to: ends[1], mode: .fastest))
    }
}
