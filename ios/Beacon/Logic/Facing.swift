import Foundation

// PURE LOGIC: which way she is facing, in degrees clockwise from north, from how the phone is held.
// A compass reading alone points along the phone's top edge. That is right while the phone lies flat like a
// paper map, but held upright in front of her face the top edge points at the sky and the reading flips.
// So: lying flat or tilted, use the top edge; held up (more than about 45 degrees), use where the back of the
// phone points, which is what she is looking at. Both agree in between, so the arrow never jumps.
//
// Vectors are in the motion frame "X north, Z up" (so Y is west). gravityZ is gravity along the phone's own
// screen axis: -1 lying flat face up, 0 held upright.
enum Facing {
    struct Vector: Equatable { var x: Double, y: Double, z: Double }

    static func degrees(top: Vector, back: Vector, gravityZ: Double) -> Double? {
        let upright = gravityZ > -0.7   // tilted up more than about 45 degrees
        let v = upright ? back : top
        guard hypot(v.x, v.y) > 0.15 else { return nil }   // pointing almost straight up or down: no direction
        let d = atan2(-v.y, v.x) * 180 / .pi               // east is -Y
        return d < 0 ? d + 360 : d
    }

    // The short way to turn from one direction to another, -180 to 180: from 359 to 1 is 2, not -358, so the
    // arrow and the map never spin all the way round at north.
    static func turn(from a: Double, to b: Double) -> Double {
        let d = (b - a).truncatingRemainder(dividingBy: 360)
        return d > 180 ? d - 360 : d < -180 ? d + 360 : d
    }
}

// PURE LOGIC: which way round the motion sensors' numbers are read. There are four readings (the matrix read by
// rows or by columns, and turned half round or not); only one is right on a given phone. While the phone lies
// flat, the plain compass is right, so each reading earns a vote when its top-edge direction agrees with the
// compass. Once one leads clearly, it is used, also with the phone held upright. Until then: the plain compass.
extension Facing {
    struct Calibration: Equatable {
        private(set) var votes = [0, 0, 0, 0]
        private(set) var chosen: Int?

        init() {}
        // saved: 1...4 = a reading learned earlier (0 = none yet).
        init(saved: Int) { if (1...4).contains(saved) { chosen = saved - 1 } }

        static func turned(_ d: Double, _ i: Int) -> Double { i >= 2 ? (d + 180).truncatingRemainder(dividingBy: 360) : d }
        static func apart(_ a: Double, _ b: Double) -> Double { abs((a - b + 540).truncatingRemainder(dividingBy: 360) - 180) }

        // flatTops: the top-edge direction by rows and by columns (nil where it can't tell); compass: degrees.
        mutating func vote(rows: Double?, columns: Double?, compass: Double) {
            guard chosen == nil else { return }
            for i in 0..<4 {
                guard let d = (i % 2 == 0 ? rows : columns) else { continue }
                if Self.apart(Self.turned(d, i), compass) < 25 { votes[i] += 1 } else { votes[i] = max(0, votes[i] - 1) }
            }
            let order = votes.indices.sorted { votes[$0] > votes[$1] }
            if votes[order[0]] >= 8, votes[order[0]] - votes[order[1]] >= 4 { chosen = order[0] }
        }
    }
}
