import Foundation

// PURE LOGIC: Beacon's own walking router (the iOS twin of web/js/walkroute.js). Streets from OpenStreetMap ->
// a graph -> the cheapest path. "Cheapest" = metres x a factor per street: main and lit streets cost less (busier
// at night), alleys and paths more, and anything inside an area to avoid costs 25 times as much.
// Runs on the phone, so it works with no signal once the streets are saved. Points are [lat, lng].
enum WalkRouter {
    struct Edge: Equatable, Sendable {
        var to: Int
        var len: Double
        var factor: Double
        var name: Int
        var danger: Bool
        var quiet: Int      // bit 1 unlit footpath, 2 underpass, 4 path through a park
    }

    struct Graph: Sendable {
        var nodes: [[Double]] = []
        var adj: [[Edge]] = []
        var names: [String] = [""]
    }

    struct Step: Equatable, Sendable { var name: String; var m: Int }
    struct Quiet: Equatable, Sendable { var unlit = 0; var underpass = 0; var park = 0 }

    struct Route: Equatable, Sendable {
        var path: [[Double]]
        var metres: Int
        var minutes: Int
        var dangerMetres: Int
        var steps: [Step]
        var quiet: Quiet
    }

    enum Mode: Sendable { case safe, fastest }

    static func meters(_ a: [Double], _ b: [Double]) -> Double {
        GeoPoint(lat: a[0], lng: a[1]).meters(to: GeoPoint(lat: b[0], lng: b[1]))
    }

    // Streets you can't or shouldn't walk on.
    private static let noWalk: Set<String> = ["motorway", "motorway_link", "trunk_link", "construction", "proposed", "raceway", "bus_guideway", "abandoned", "platform", "corridor", "elevator"]

    static func walkable(_ t: [String: String]) -> Bool {
        guard let hw = t["highway"], !noWalk.contains(hw) else { return false }
        if ["no", "private"].contains(t["foot"] ?? "") { return false }
        if ["no", "private"].contains(t["access"] ?? "") && !["yes", "designated", "permissive"].contains(t["foot"] ?? "") { return false }
        return true
    }

    private static let busy: [String: Double] = ["primary": 0.8, "secondary": 0.85, "tertiary": 0.9, "primary_link": 0.85, "secondary_link": 0.9, "tertiary_link": 0.9, "trunk": 0.9,
                                                 "pedestrian": 0.85, "residential": 1.15, "living_street": 1.1, "unclassified": 1.15, "service": 1.6, "footway": 1.4, "path": 2.2,
                                                 "track": 2.5, "steps": 1.8, "cycleway": 1.5, "alley": 2.5]

    // How safe a street feels at night, as a cost factor (lower = preferred).
    static func safetyFactor(_ t: [String: String]) -> Double {
        var f = busy[t["service"] == "alley" ? "alley" : t["highway"] ?? ""] ?? 1.2
        if ["yes", "24/7", "automatic"].contains(t["lit"] ?? "") { f *= 0.8 }
        if t["lit"] == "no" { f *= 1.5 }
        if t["tunnel"] == "yes" || t["tunnel"] == "building_passage" { f *= 1.5 }
        return f
    }

    private static let foot: Set<String> = ["footway", "path", "track", "steps", "cycleway", "bridleway"]

    // "Quiet after dark" (OpenStreetMap tags, not crime data). An amber note on the route only.
    static func quietBits(_ t: [String: String], inPark: Bool = false) -> Int {
        let hw = t["highway"] ?? ""
        var q = 0
        if foot.contains(hw) && (t["lit"] == "no" || (["path", "track"].contains(hw) && t["lit"] != "yes")) { q |= 1 }
        if t["tunnel"] == "yes" && foot.contains(hw) { q |= 2 }
        if inPark && foot.contains(hw) && t["lit"] != "yes" { q |= 4 }
        return q
    }

    // Point-in-polygon (ray casting). poly = [[lat, lng], ...].
    static func inside(_ p: [Double], _ poly: [[Double]]) -> Bool {
        ZoneChecker.isInside(GeoPoint(lat: p[0], lng: p[1]), polygon: poly)
    }

    private static func parks(_ ways: [OsmElement]) -> [[[Double]]] {
        ways.compactMap { w in
            let t = w.tags ?? [:]
            guard let g = w.geometry, g.count >= 4, t["leisure"] == "park" || t["landuse"] == "grass" else { return nil }
            let ring = g.map { [$0.lat, $0.lon] }
            if t["landuse"] == "grass" && areaM2(ring) < 10_000 { return nil }
            return ring
        }
    }

    static func areaM2(_ ring: [[Double]]) -> Double {
        let k = 111_320 * cos(ring[0][0] * .pi / 180)
        var a = 0.0
        var j = ring.count - 1
        for i in ring.indices { a += (ring[j][1] * k) * (ring[i][0] * 110_540) - (ring[i][1] * k) * (ring[j][0] * 110_540); j = i }
        return abs(a / 2)
    }

    // Overpass "out geom" ways -> graph. `avoid`: rings of the areas to avoid.
    static func buildGraph(_ ways: [OsmElement], avoid: [[[Double]]] = []) -> Graph {
        var g = Graph()
        var ids: [String: Int] = [:]
        var nameIx: [String: Int] = ["": 0]
        let parkRings = parks(ways)
        func node(_ p: OsmElement.Point) -> Int {
            let k = Fixed.format("%.6f,%.6f", p.lat, p.lon)
            if let i = ids[k] { return i }
            ids[k] = g.nodes.count; g.nodes.append([p.lat, p.lon]); g.adj.append([])
            return g.nodes.count - 1
        }
        for w in ways {
            guard let geo = w.geometry, geo.count >= 2, let t = w.tags, walkable(t) else { continue }
            let nm = t["name"] ?? t["ref"] ?? ""
            if nameIx[nm] == nil { nameIx[nm] = g.names.count; g.names.append(nm) }
            let n = nameIx[nm]!
            for i in 1..<geo.count {
                let a = node(geo[i - 1]), b = node(geo[i])
                let len = meters(g.nodes[a], g.nodes[b])
                let mid = [(g.nodes[a][0] + g.nodes[b][0]) / 2, (g.nodes[a][1] + g.nodes[b][1]) / 2]
                let danger = avoid.contains { inside(mid, $0) }
                let q = quietBits(t, inPark: !parkRings.isEmpty && parkRings.contains { inside(mid, $0) })
                let f = safetyFactor(t) * (q & 4 != 0 ? 1.3 : 1)
                g.adj[a].append(Edge(to: b, len: len, factor: f, name: n, danger: danger, quiet: q))
                g.adj[b].append(Edge(to: a, len: len, factor: f, name: n, danger: danger, quiet: q))
            }
        }
        return g
    }

    static func nearestNode(_ g: Graph, _ p: [Double]) -> (i: Int, m: Double) {
        var best = -1, bd = Double.infinity
        for i in g.nodes.indices where !g.adj[i].isEmpty {
            let d = meters(p, g.nodes[i])
            if d < bd { bd = d; best = i }
        }
        return (best, bd)
    }

    // An address often sits on a bit of path joined to nothing (inside a building, a courtyard). Returns each point
    // moved to the nearest node of the biggest connected set of streets, so there is a way between them; nil when
    // the graph has no streets. (web/live/js/trips.js onMainStreets)
    static func onMainStreets(_ g: Graph, _ points: [[Double]]) -> [[Double]]? {
        var comp = [Int](repeating: -1, count: g.nodes.count)
        var main = -1, mainSize = 0
        for i in g.nodes.indices where comp[i] < 0 && !g.adj[i].isEmpty {
            var size = 0, stack = [i]
            comp[i] = i
            while let v = stack.popLast() {
                size += 1
                for e in g.adj[v] where comp[e.to] < 0 { comp[e.to] = i; stack.append(e.to) }
            }
            if size > mainSize { mainSize = size; main = i }
        }
        guard main >= 0 else { return nil }
        return points.map { p in
            var best = p, bd = Double.infinity
            for i in g.nodes.indices where comp[i] == main {
                let d = meters(p, g.nodes[i])
                if d < bd { bd = d; best = g.nodes[i] }
            }
            return best
        }
    }

    // Dijkstra. fastest = plain metres; safe = metres x safety factor x 25 inside areas to avoid.
    static func route(_ g: Graph, from: [Double], to: [Double], mode: Mode = .safe) -> Route? {
        let s = nearestNode(g, from).i, t = nearestNode(g, to).i
        guard s >= 0, t >= 0 else { return nil }
        var dist = [Double](repeating: .infinity, count: g.nodes.count)
        var prev = [Int](repeating: -1, count: g.nodes.count), via = [Int](repeating: -1, count: g.nodes.count)
        var heap = MinHeap()
        dist[s] = 0; heap.push(0, s)
        while let (d, a) = heap.pop() {
            if d > dist[a] { continue }
            if a == t { break }
            for (k, e) in g.adj[a].enumerated() {
                let c = mode == .fastest ? e.len : e.len * e.factor * (e.danger ? 25 : 1)
                if d + c < dist[e.to] { dist[e.to] = d + c; prev[e.to] = a; via[e.to] = k; heap.push(d + c, e.to) }
            }
        }
        guard dist[t] < .infinity else { return nil }
        var path: [[Double]] = [], edges: [Edge] = []
        var v = t
        while v != -1 { path.append(g.nodes[v]); if prev[v] != -1 { edges.append(g.adj[prev[v]][via[v]]) }; v = prev[v] }
        path.reverse(); edges.reverse()
        let metres = edges.reduce(0) { $0 + $1.len }, inDanger = edges.filter(\.danger).reduce(0) { $0 + $1.len }
        func quiet(_ bit: Int) -> Int { Int(edges.filter { $0.quiet & bit != 0 }.reduce(0) { $0 + $1.len }.rounded()) }
        return Route(path: path, metres: Int(metres.rounded()), minutes: Int((metres / 80).rounded()), dangerMetres: Int(inDanger.rounded()),
                     steps: steps(g, edges), quiet: Quiet(unlit: quiet(1), underpass: quiet(2), park: quiet(4)))
    }

    // Walking distance (plain metres) from `from` to every node up to maxM; infinity beyond.
    static func walkDistances(_ g: Graph, from: [Double], maxM: Double = 2400) -> [Double] {
        var dist = [Double](repeating: .infinity, count: g.nodes.count)
        let s = nearestNode(g, from).i
        guard s >= 0 else { return dist }
        var heap = MinHeap()
        dist[s] = 0; heap.push(0, s)
        while let (d, a) = heap.pop() {
            if d > dist[a] { continue }
            for e in g.adj[a] where d + e.len < dist[e.to] && d + e.len <= maxM { dist[e.to] = d + e.len; heap.push(d + e.len, e.to) }
        }
        return dist
    }

    // "MI Road 600 m, then Station Road 300 m" from the street names along the path.
    private static func steps(_ g: Graph, _ edges: [Edge]) -> [Step] {
        var out: [(name: String, m: Double)] = []
        for e in edges {
            let n = g.names[e.name].isEmpty ? "unnamed street" : g.names[e.name]
            if let last = out.last, last.name == n { out[out.count - 1].m += e.len } else { out.append((n, e.len)) }
        }
        return out.filter { $0.m > 40 }.map { Step(name: $0.name, m: Int($0.m.rounded())) }
    }

    // The streets to fetch for a walk: the box around both ends plus a margin (web/js/trip.js boxFor).
    static func boxFor(_ a: [Double], _ b: [Double], marginM: Double = 700) -> [Double] {
        let dLat = marginM / 111_320 + 0.0005, midLat = (a[0] + b[0]) / 2
        let dLng = marginM / (111_320 * cos(midLat * .pi / 180)) + 0.0005
        return [min(a[0], b[0]) - dLat, min(a[1], b[1]) - dLng, max(a[0], b[0]) + dLat, max(a[1], b[1]) + dLng]
    }

    static func streetsQuery(box b: [Double]) -> String {
        let s = b.map { Fixed.format("%.6f", $0) }.joined(separator: ",")
        return "[out:json][timeout:60];(way[\"highway\"](\(s));way[\"leisure\"=\"park\"](\(s));way[\"landuse\"=\"grass\"](\(s)););out geom tags;"
    }

    // With no route: how far, and which way, in eight compass points.
    static func directionTo(_ from: [Double], _ to: [Double]) -> (metres: Int, compass: String) {
        let rad = { (d: Double) in d * .pi / 180 }
        let y = sin(rad(to[1] - from[1])) * cos(rad(to[0]))
        let x = cos(rad(from[0])) * sin(rad(to[0])) - sin(rad(from[0])) * cos(rad(to[0])) * cos(rad(to[1] - from[1]))
        let bearing = (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        let compass = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        return (Int(meters(from, to).rounded()), compass[Int((bearing / 45).rounded()) % 8])
    }

    // "Rua do Lavradio 600 m, then Av. Mem de Sá 300 m" (the first three streets), for the route card.
    // A longer walk ends with "then follow the blue line", so three streets never read as the whole way.
    static func stepsText(_ steps: [Step]) -> String {
        steps.prefix(3).map { "\($0.name) \(NearbyFeed.distance($0.m))" }.joined(separator: ", then ") + (steps.count > 3 ? ", then follow the blue line." : steps.isEmpty ? "" : ".")
    }
}

// A small binary min-heap of (cost, node) for Dijkstra.
private struct MinHeap {
    private var items: [(Double, Int)] = []
    mutating func push(_ cost: Double, _ node: Int) {
        items.append((cost, node))
        var i = items.count - 1
        while i > 0 { let p = (i - 1) / 2; if items[p].0 <= items[i].0 { break }; items.swapAt(p, i); i = p }
    }
    mutating func pop() -> (Double, Int)? {
        guard let top = items.first else { return nil }
        let last = items.removeLast()
        if !items.isEmpty {
            items[0] = last
            var i = 0
            while true {
                let l = 2 * i + 1, r = l + 1
                var m = i
                if l < items.count && items[l].0 < items[m].0 { m = l }
                if r < items.count && items[r].0 < items[m].0 { m = r }
                if m == i { break }
                items.swapAt(m, i); i = m
            }
        }
        return top
    }
}
