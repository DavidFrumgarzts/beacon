import Foundation

// PURE LOGIC: red zones from police data, and which of them to show (the iOS twin of web/js/unsafe.js).
// A zone is where official crime reports cluster, worked out by arithmetic (no AI picks areas). They're drawn and
// routed around at night, and walking into one alerts her people (AreaAlerts.alertZones).
enum Hotspots {
    static let cellM = 150.0, minCount = 5, topShare = 0.05, walkM = 2400.0, maxZones = 12 // 30 min at 80 m/min

    private static let word = ["robbery": ("robbery", "robberies"), "assault": ("assault", "assaults"), "theft": ("street theft", "street thefts")]

    static func list(_ xs: [String]) -> String {
        xs.count < 2 ? xs.joined() : xs.dropLast().joined(separator: ", ") + " and " + xs.last!
    }

    private struct Cell { var ix: Int; var iy: Int; var n = 0; var kinds: [String: Int] = [:]; var streets: [String: Int] = [:] }

    // Bins reports into ~150 m cells; a cell is hot with at least 5 reports AND in the top 5% of the cells with
    // any report (so a busy district isn't all red). Touching hot cells merge into one zone (one ring per cell).
    static func hotspots(_ incidents: [CrimeData.Incident], meta: CrimeData.Meta = .init(), cell: Double = cellM, min: Int = minCount, top: Double = topShare) -> [AvoidArea] {
        guard let first = incidents.first else { return [] }
        let lat0 = first.lat, lng0 = first.lng, kx = 111_320 * cos(lat0 * .pi / 180), ky = 110_540.0
        var cells: [String: Cell] = [:]
        var order: [String] = []
        for p in incidents {
            let ix = Int(floor((p.lng - lng0) * kx / cell)), iy = Int(floor((p.lat - lat0) * ky / cell)), k = "\(ix),\(iy)"
            if cells[k] == nil { cells[k] = Cell(ix: ix, iy: iy); order.append(k) }
            cells[k]!.n += 1
            cells[k]!.kinds[p.kind, default: 0] += 1
            if !p.street.isEmpty { cells[k]!.streets[p.street, default: 0] += 1 }
        }
        let counts = cells.values.map(\.n).sorted(by: >)
        let k = Int(ceil(Double(counts.count) * top))
        var cut = counts[k - 1]
        if counts.filter({ $0 >= cut }).count > 2 * k { cut += 1 } // many cells tied at the cut: only the ones above it
        cut = Swift.max(min, cut)
        let hotKeys = order.filter { cells[$0]!.n >= cut }
        let hot = Set(hotKeys)
        var seen = Set<String>()
        var zones: [AvoidArea] = []
        func toLL(_ x: Double, _ y: Double) -> [Double] { [((lat0 + y / ky) * 1e6).rounded() / 1e6, ((lng0 + x / kx) * 1e6).rounded() / 1e6] }
        for k0 in hotKeys where !seen.contains(k0) {
            var group: [Cell] = [], stack = [k0]
            seen.insert(k0)
            while let key = stack.popLast() {
                let c = cells[key]!
                group.append(c)
                for dx in -1...1 { for dy in -1...1 {
                    let nk = "\(c.ix + dx),\(c.iy + dy)"
                    if hot.contains(nk) && !seen.contains(nk) { seen.insert(nk); stack.append(nk) }
                } }
            }
            let rings = group.map { c in [(c.ix, c.iy), (c.ix + 1, c.iy), (c.ix + 1, c.iy + 1), (c.ix, c.iy + 1)].map { toLL(Double($0.0) * cell, Double($0.1) * cell) } }
            let n = group.reduce(0) { $0 + $1.n }
            var kinds: [String: Int] = [:], streets: [String: Int] = [:]
            for c in group { kinds.merge(c.kinds, uniquingKeysWith: +); streets.merge(c.streets, uniquingKeysWith: +) }
            let cx = group.reduce(0.0) { $0 + (Double($1.ix) + 0.5) * cell } / Double(group.count)
            let cy = group.reduce(0.0) { $0 + (Double($1.iy) + 0.5) * cell } / Double(group.count)
            let street = streets.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.first?.key
            zones.append(zone(n: n, kinds: kinds, rings: rings, center: toLL(cx, cy), street: street, meta: meta))
        }
        return Array(zones.sorted { $0.count > $1.count }.prefix(maxZones))
    }

    private static func zone(n: Int, kinds: [String: Int], rings: [[[Double]]], center: [Double], street: String?, meta: CrimeData.Meta) -> AvoidArea {
        let night = meta.night
        let parts = ["robbery", "assault", "theft"].compactMap { k -> String? in
            guard let c = kinds[k], c > 0, let w = word[k] else { return nil }
            return "\(c) \(c == 1 ? w.0 : w.1)"
        }
        let name = street.map { "Around \($0)" } ?? (night ? "Busy for street crime at night" : "Busy for street crime")
        return AvoidArea(id: Fixed.format("police-%.4f,%.4f", center[0], center[1]), name: name,
                         why: "\(list(parts)) reported here\(night ? " at night" : "") in the \(meta.period).",
                         origin: AvoidArea.policeData, rings: rings, fromHour: 18, toHour: 6, count: n, center: center,
                         period: meta.period, licence: meta.licence).withSource(meta.source)
    }

    static func inZone(_ p: [Double], _ z: AvoidArea) -> Bool { z.rings.contains { WalkRouter.inside(p, $0) } }

    // Does the polyline touch the zone? (a point inside, or a segment crossing an edge)
    static func crosses(_ line: [[Double]], _ z: AvoidArea) -> Bool {
        guard !line.isEmpty else { return false }
        if line.contains(where: { inZone($0, z) }) { return true }
        func ccw(_ a: [Double], _ b: [Double], _ c: [Double]) -> Bool { (c[0] - a[0]) * (b[1] - a[1]) > (b[0] - a[0]) * (c[1] - a[1]) }
        func hit(_ a: [Double], _ b: [Double], _ c: [Double], _ d: [Double]) -> Bool { ccw(a, c, d) != ccw(b, c, d) && ccw(a, b, c) != ccw(a, b, d) }
        for ring in z.rings where ring.count > 1 {
            for i in 1..<line.count {
                var k = ring.count - 1
                for j in ring.indices { if hit(line[i - 1], line[i], ring[k], ring[j]) { return true }; k = j }
            }
        }
        return false
    }

    // Straight-line metres from `at` to the zone (0 inside), to its nearest corner like the web app.
    static func metresTo(_ at: [Double], _ z: AvoidArea) -> Double {
        if inZone(at, z) { return 0 }
        return z.points.map { WalkRouter.meters(at, $0) }.min() ?? .infinity
    }

    // Which zones to draw: within a 30-minute walk of her, or touching one of her planned routes. With a street
    // graph that covers her, walking distance counts; otherwise straight-line distance (walkM).
    static func zonesToShow(_ zones: [AvoidArea], at: [Double]?, graph: WalkRouter.Graph? = nil, lines: [[[Double]]] = []) -> [AvoidArea] {
        guard let at else { return zones.filter { z in lines.contains { crosses($0, z) } } }
        var dist: [Double]?
        if let g = graph, !g.nodes.isEmpty {
            let d = WalkRouter.walkDistances(g, from: at, maxM: walkM)
            if d.contains(0) && WalkRouter.nearestNode(g, at).m < 150 { dist = d }
        }
        return zones.filter { z in
            if lines.contains(where: { crosses($0, z) }) { return true }
            if let dist, let g = graph {
                var covered = false
                for i in g.nodes.indices where inZone(g.nodes[i], z) {
                    covered = true
                    if dist[i] <= walkM { return true }
                }
                if covered { return false } // the streets reach it, but more than 30 minutes away on foot
            }
            return metresTo(at, z) <= walkM
        }
    }

    // The warning when the line crosses a red zone from police data, or nil.
    static func passesLine(_ line: [[Double]], zones: [AvoidArea]) -> String? {
        zones.first { $0.isPolice && crosses(line, $0) }
            .map { "Passes a red zone from police data\($0.name.hasPrefix("Around ") ? " (\($0.name.dropFirst(7)))" : "")." }
    }

    // The police-data line for the walk, or "".
    static func zoneLine(safe: WalkRouter.Route?, fastest: WalkRouter.Route?, zones: [AvoidArea]) -> String {
        let police = zones.filter(\.isPolice)
        guard let safe, !police.isEmpty else { return "" }
        if let passes = passesLine(safe.path, zones: police) { return passes }
        let around = fastest.map { f in police.filter { crosses(f.path, $0) }.count } ?? 0
        return around == 0 ? "" : "Goes around \(around == 1 ? "a red zone" : "\(around) red zones") from police data."
    }

    // The amber "quiet after dark" note for a route (OpenStreetMap tags), or "". Ignores bits under 40 m.
    static func quietNote(_ r: WalkRouter.Route?) -> String {
        guard let q = r?.quiet else { return "" }
        let parts = [q.unlit >= 40 ? "unlit footpath" : nil, q.underpass >= 40 ? "an underpass" : nil, q.park >= 40 ? "a path through a park" : nil].compactMap { $0 }
        return parts.isEmpty ? "" : "Part of this route is \(list(parts)), quiet after dark."
    }

    // The outline of a police zone: the cell edges that belong to only one cell (shared inner edges cancel out).
    static func outline(_ z: AvoidArea) -> [[[Double]]] {
        var count: [String: (Int, [[Double]])] = [:]
        for ring in z.rings {
            for i in ring.indices {
                let a = ring[i], b = ring[(i + 1) % ring.count]
                let ka = Fixed.format("%.6f,%.6f", a[0], a[1]), kb = Fixed.format("%.6f,%.6f", b[0], b[1])
                let key = ka < kb ? ka + "|" + kb : kb + "|" + ka
                count[key] = ((count[key]?.0 ?? 0) + 1, [a, b])
            }
        }
        return count.keys.sorted().compactMap { count[$0]!.0 == 1 ? count[$0]!.1 : nil }
    }
}

private extension AvoidArea {
    func withSource(_ url: String) -> AvoidArea {
        var a = self
        if !url.isEmpty { a.sources = [Source(url: url, site: CrimeData.sourceName(url), type: "official")] }
        return a
    }
}
