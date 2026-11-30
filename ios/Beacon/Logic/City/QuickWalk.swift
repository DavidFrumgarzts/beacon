import Foundation

// PURE LOGIC: the quick walk. Apple's walking route is asked for first; when it touches no area to avoid, it is
// shown at once and Beacon's own router (WalkRouter, which needs every street in the area) isn't needed.
// Points are [lat, lng]. Tested in QuickWalkTests.
enum QuickWalk {
    static let stepMetres = 15.0
    static let metresPerMinute = 80.0   // the same walking pace as WalkRouter and the website

    // True when the line passes through any of the rings: every corner of the line and a point every ~15 m
    // between two corners is tested, so a line that clips an area between two corners counts too.
    static func touches(_ path: [[Double]], rings: [[[Double]]]) -> Bool {
        let rings = rings.filter { $0.count >= 3 }
        guard !rings.isEmpty, let first = path.first else { return false }
        func inAny(_ p: [Double]) -> Bool { rings.contains { WalkRouter.inside(p, $0) } }
        if inAny(first) { return true }
        for i in path.indices.dropFirst() {
            let a = path[i - 1], b = path[i]
            let parts = max(1, Int((WalkRouter.meters(a, b) / stepMetres).rounded(.up)))
            for k in 1...parts {
                let t = Double(k) / Double(parts)
                if inAny([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]) { return true }
            }
        }
        return false
    }

    // Minutes at Beacon's own walking pace, so the number matches the rest of the app. Never 0.
    static func minutes(metres: Int) -> Int { max(1, Int((Double(metres) / metresPerMinute).rounded())) }
}
