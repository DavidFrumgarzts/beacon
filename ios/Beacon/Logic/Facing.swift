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
}
