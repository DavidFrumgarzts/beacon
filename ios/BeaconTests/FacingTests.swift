import XCTest
@testable import Beacon

// The arrow on the map points the way she faces, however she holds the phone (Logic/Facing.swift).
final class FacingTests: XCTestCase {
    private typealias V = Facing.Vector
    private let north = V(x: 1, y: 0, z: 0), east = V(x: 0, y: -1, z: 0), south = V(x: -1, y: 0, z: 0), up = V(x: 0, y: 0, z: 1), down = V(x: 0, y: 0, z: -1)

    func testFlatLikeAPaperMapUsesTheTopEdge() throws {
        // Lying flat, top edge to the east; the back points at the ground.
        XCTAssertEqual(try XCTUnwrap(Facing.degrees(top: east, back: down, gravityZ: -1)), 90, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(Facing.degrees(top: north, back: down, gravityZ: -1)), 0, accuracy: 0.01)
    }

    func testHeldUprightUsesWhereTheBackPoints() throws {
        // Held up in front of her while she faces east: the top edge points at the sky, the back points east.
        XCTAssertEqual(try XCTUnwrap(Facing.degrees(top: up, back: east, gravityZ: 0)), 90, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(Facing.degrees(top: up, back: south, gravityZ: 0)), 180, accuracy: 0.01)
    }

    func testTiltedHalfwayBothAgree() throws {
        // Tilted 45 degrees up while facing north: top is north-and-up, back is north-and-down.
        let top = V(x: 0.707, y: 0, z: 0.707), back = V(x: 0.707, y: 0, z: -0.707)
        XCTAssertEqual(try XCTUnwrap(Facing.degrees(top: top, back: back, gravityZ: -0.75)), 0, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(Facing.degrees(top: top, back: back, gravityZ: -0.65)), 0, accuracy: 0.01)
    }

    func testNoDirectionWhenPointingStraightUp() {
        XCTAssertNil(Facing.degrees(top: up, back: up, gravityZ: 0))
    }
}

final class FacingCalibrationTests: XCTestCase {
    func testPicksTheReadingThatAgreesWithTheCompassWhileFlat() {
        // On this phone the columns reading is right but half turned: it says 270 when the compass says 90.
        var c = Facing.Calibration()
        for compass in stride(from: 0.0, to: 360, by: 20) {
            let truth = compass
            c.vote(rows: (360 - truth).truncatingRemainder(dividingBy: 360), columns: (truth + 180).truncatingRemainder(dividingBy: 360), compass: compass)
        }
        XCTAssertEqual(c.chosen, 3)
        XCTAssertEqual(Facing.Calibration.turned(270, 3), 90, accuracy: 0.01)
    }

    func testWaitsWhileReadingsCannotBeToldApart() {
        // Facing north only: rows and columns agree, so nothing is chosen yet.
        var c = Facing.Calibration()
        for _ in 0..<20 { c.vote(rows: 0, columns: 0, compass: 0) }
        XCTAssertNil(c.chosen)
    }
}
