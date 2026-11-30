import Foundation

// PURE LOGIC: the short route card and the walking map ("Navigate"): what they warn about, how far is left, whether
// she is on the blue line, and where the map looks. Only distances are said, never turns: Apple's routes and
// Beacon's own don't both know their streets. Nothing here can change the walk. Points are [lat, lng].

// What a route can't get around, as facts. Every Walk needs one, so short wording can't lose a warning.
struct WalkRisks: Equatable, Sendable {
    var dangerMetres: Int      // metres of the route inside areas to avoid
    var placeInside: Bool      // the place itself is inside one
    var policeZone: String?    // "Passes a red zone from police data…", only when it does
    var touchesArea = false    // the line touches an area (not police data) the place isn't in, however little of it

    static let touches = "This route touches an area to avoid."
    static let none = WalkRisks(dangerMetres: 0, placeInside: false, policeZone: nil)

    // These risks, and what these areas add to them; nothing is ever taken away. `line` is the whole blue line,
    // with the straight pieces at both ends: dangerMetres only counts streets whose middle is inside an area.
    // Used when the route is made, and again for areas that load after that (CityService.risks).
    func adding(line: [[Double]], to place: GeoPoint, areas: [AvoidArea]) -> WalkRisks {
        let end = [place.lat, place.lng]
        var r = self
        r.placeInside = placeInside || areas.contains { Hotspots.inZone(end, $0) }
        r.policeZone = policeZone ?? Hotspots.passesLine(line, zones: areas)
        r.touchesArea = touchesArea || areas.contains { !$0.isPolice && !Hotspots.inZone(end, $0) && Hotspots.crosses(line, $0) }
        return r
    }

    // One short line each. The card and the walking map both show all of them, always.
    func warnings(_ name: String) -> [String] {
        [dangerMetres > 0 ? "No way around it: \(NearbyFeed.distance(dangerMetres)) through an area to avoid." : nil,
         touchesArea && dangerMetres == 0 ? Self.touches : nil,   // otherwise the line above already says it goes through one
         placeInside ? Destination.insideText(name) : nil, policeZone].compactMap { $0 }
    }
}

// The card's description, in place when she taps its info button: only calm extras, one per line. The warnings are
// WalkRisks and always in view, so "Passes a red zone…" is never repeated here.
enum RouteDetails {
    static let dashes = "Grey dashes: the shortest way."   // not "Blue: around the red areas": not every route is

    // `risks` as they are now: with any warning on the card, nothing here says the way goes around areas or has none.
    static func lines(way: [String], avoidedAreas: Int, zoneLine: String, quietNote: String, note: String, dashed: Bool, risks: WalkRisks) -> [String] {
        let clear = risks == .none
        return (claims(way, allowed: clear) + [clear && avoidedAreas > 0 ? "Goes around \(avoidedAreas == 1 ? "an area" : "\(avoidedAreas) areas") to avoid at night." : "",
                clear && !zoneLine.hasPrefix("Passes") ? zoneLine : "", quietNote, note, dashed ? dashes : ""]).filter { !$0.isEmpty }
    }

    // `way` without its lines about areas to avoid, unless they are known to be true: the areas were loaded when the
    // route was made, and no warning shows.
    static func claims(_ way: [String], allowed: Bool) -> [String] {
        allowed ? way : way.filter { $0 != Destination.quickWayDetails && $0 != Destination.goesAround }
    }
}

// The walk she pressed Navigate on. It only remembers which one, so it can't outlive the walk or change it.
struct GuideSession: Equatable, Sendable {
    static let extraMinutes = 20

    var key: String            // Walk.key
    var to: GeoPoint
    var minutes: Int
    var startedAt: Millis
    private(set) var arrived = false   // stays true once a good reading said so: only a tap closes the walk

    init(key: String, to: GeoPoint, minutes: Int, startedAt: Millis) {
        self.key = key; self.to = to; self.minutes = minutes; self.startedAt = startedAt
    }

    mutating func onFix(_ fix: LocationFix?) {
        if WalkActivityWording.hasArrived(fix: fix, at: to, since: startedAt) { arrived = true }
    }

    // How long the screen stays on: until she arrives, or 20 minutes past the planned time, so a walk she forgot
    // to end can't empty the battery. Counted from when she pressed Navigate, whatever is drawn again.
    func screenOnFor(now: Millis) -> Millis {
        arrived ? 0 : max(0, startedAt + Millis(minutes + Self.extraMinutes) * 60_000 - now)
    }
}

enum WalkGuide {
    // MARK: where she is along the line

    struct Spot: Equatable {
        var left: Double       // metres of the line still to walk
        var off: Double        // metres from her to the line
        var ahead: Double?     // which way the line goes from there, in degrees from north; nil at its end
    }

    // Measured to the line itself, not its corners. Where the line passes the same spot twice, the first time
    // counts, so what is left is never too little.
    static func spot(on path: [[Double]], at p: GeoPoint) -> Spot? {
        guard !path.isEmpty else { return nil }
        // Flat metres around her (she is 0, 0): exact enough for a walk.
        let ky = 111_195.0, kx = ky * cos(GeoPoint.radians(p.lat))
        let pts = path.map { (x: ($0[1] - p.lng) * kx, y: ($0[0] - p.lat) * ky) }
        guard pts.count > 1 else { return Spot(left: 0, off: hypot(pts[0].x, pts[0].y), ahead: nil) }
        var total = 0.0
        var hits: [(off: Double, done: Double)] = []   // for each piece of the line: how near it comes, and how far along that is
        for i in 1..<pts.count {
            let a = pts[i - 1], dx = pts[i].x - a.x, dy = pts[i].y - a.y, length = hypot(dx, dy)
            let t = length == 0 ? 0 : min(1, max(0, -(a.x * dx + a.y * dy) / (length * length)))
            hits.append((hypot(a.x + t * dx, a.y + t * dy), total + t * length))
            total += length
        }
        let near = hits.map(\.off).min()! + 15   // GPS can't tell lines this close apart
        let first = hits.firstIndex { $0.off <= near }!
        let hit = hits[first...].prefix { $0.off <= near }.min { $0.off < $1.off }!
        let now = point(pts, at: hit.done), next = point(pts, at: hit.done + 30)
        let dx = next.x - now.x, dy = next.y - now.y
        let degrees = atan2(dx, dy) * 180 / .pi
        return Spot(left: total - hit.done, off: hit.off, ahead: hypot(dx, dy) < 5 ? nil : degrees < 0 ? degrees + 360 : degrees)
    }

    // The point this many metres along the line (its end, if that is past it).
    private static func point(_ pts: [(x: Double, y: Double)], at metres: Double) -> (x: Double, y: Double) {
        var rest = metres
        for i in 1..<pts.count {
            let a = pts[i - 1], b = pts[i], length = hypot(b.x - a.x, b.y - a.y)
            if length > 0, rest <= length { return (a.x + (b.x - a.x) * rest / length, a.y + (b.y - a.y) * rest / length) }
            rest -= length
        }
        return pts[pts.count - 1]
    }

    // MARK: what the screen says

    enum Status: Equatable {
        case going(metres: Int), offLine, finding, lost, locationOff, arrived

        // The line over the map; nil while she is on the blue line. Off the line it never says "go back": the
        // straight way back could cross an area to avoid.
        var message: String? {
            switch self {
            case .going: nil
            case .offLine: "You're off the blue line."
            case .finding: "Finding where you are…"
            case .lost: "GPS lost. The map may be behind."
            case .locationOff: "Location is off. Turn it on in Settings."
            case .arrived: "You've arrived."
            }
        }

        // How far and how long is left, only while that is known.
        var left: (distance: String, minutes: String)? {
            guard case .going(let metres) = self else { return nil }
            return (NearbyFeed.distance(metres), "\(QuickWalk.minutes(metres: metres)) min")
        }
    }

    static let offMetres = 50.0, oldAfter: Millis = 60_000

    // Says how far is left, or that she left the line, only from a good, new reading (as good as "arrived" needs).
    static func status(fix: LocationFix?, path: [[Double]], now: Millis, denied: Bool, arrived: Bool) -> Status {
        if arrived { return .arrived }
        if denied { return .locationOff }
        guard let fix else { return .finding }
        if now - fix.takenAtMillis > oldAfter { return .lost }
        guard let accuracy = fix.accuracyMeters, accuracy <= WalkActivityWording.arrivedMeters, let spot = spot(on: path, at: fix.point) else { return .finding }
        if spot.off > max(offMetres, 2 * accuracy) { return .offLine }
        return .going(metres: max(10, Int((spot.left / 10).rounded()) * 10))
    }

    // MARK: where the map looks

    struct Shot: Equatable {
        var at: GeoPoint
        var heading: Double
        var distance: Double   // how high the camera is, in metres
    }

    static let close = 450.0, farthest = 5000.0

    // Close in on her, turned the way she faces. With no compass (the simulator): the way the line goes. Away from
    // the line it looks from higher up, so the line stays in view. northUp: Reduce Motion, so the map never turns.
    static func shot(at p: GeoPoint, facing: Double?, path: [[Double]], last: Shot?, northUp: Bool) -> Shot {
        let spot = spot(on: path, at: p), off = spot?.off ?? 0
        let along = off <= offMetres ? spot?.ahead : nil
        return Shot(at: p, heading: northUp ? 0 : facing ?? along ?? last?.heading ?? 0,
                    distance: off <= offMetres ? close : min(farthest, max(close, off * 9)))
    }

    // The compass changes many times a second; the camera moves only for a change she would notice.
    static func shouldMove(from last: Shot?, to next: Shot) -> Bool {
        guard let last else { return true }
        return last.at.meters(to: next.at) >= 3 || abs(Facing.turn(from: last.heading, to: next.heading)) >= 5
            || abs(next.distance - last.distance) > last.distance * 0.2
    }

    // The middle of the view: a little ahead of her, so more of the way shows in front of her than behind.
    static func middle(_ shot: Shot, northUp: Bool) -> GeoPoint {
        guard !northUp else { return shot.at }
        let metres = shot.distance * 0.1, rad = GeoPoint.radians(shot.heading)
        return GeoPoint(lat: shot.at.lat + metres * cos(rad) / 111_195,
                        lng: shot.at.lng + metres * sin(rad) / (111_195 * max(0.01, cos(GeoPoint.radians(shot.at.lat)))))
    }
}
