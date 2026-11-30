import XCTest
@testable import Beacon

final class QuickWalkTests: XCTestCase {
    // A square about 220 m wide in Chicago.
    private let square: [[Double]] = [[41.880, -87.632], [41.880, -87.629], [41.882, -87.629], [41.882, -87.632]]

    func testALineThatMissesTouchesNothing() {
        let line: [[Double]] = [[41.878, -87.640], [41.878, -87.620]]      // passes 220 m south of it
        XCTAssertFalse(QuickWalk.touches(line, rings: [square]))
        XCTAssertFalse(QuickWalk.touches(line, rings: []))
        XCTAssertFalse(QuickWalk.touches([], rings: [square]))
    }

    func testALineThatClipsACornerBetweenTwoCornersOfItsOwnTouches() {
        // Both ends are outside; the line cuts across the south-west corner of the square.
        let line: [[Double]] = [[41.8795, -87.6310], [41.8810, -87.6325]]
        XCTAssertFalse(WalkRouter.inside(line[0], square))
        XCTAssertFalse(WalkRouter.inside(line[1], square))
        XCTAssertTrue(QuickWalk.touches(line, rings: [square]))
        // A long line straight through, with no corner of its own inside.
        XCTAssertTrue(QuickWalk.touches([[41.881, -87.650], [41.881, -87.610]], rings: [[], square]))
    }

    func testALineThatEndsOrStartsInsideTouches() {
        XCTAssertTrue(QuickWalk.touches([[41.878, -87.640], [41.878, -87.6305], [41.881, -87.6305]], rings: [square]))
        XCTAssertTrue(QuickWalk.touches([[41.881, -87.6305], [41.878, -87.6305]], rings: [square]))
        XCTAssertTrue(QuickWalk.touches([[41.881, -87.6305]], rings: [square]))
    }

    func testMinutesAndWords() {
        XCTAssertEqual(QuickWalk.minutes(metres: 2900), 36)
        XCTAssertEqual(QuickWalk.minutes(metres: 20), 1)
        XCTAssertEqual(Destination.quickWayText(metres: 2900), "2.9 km · 36 min. No areas to avoid on the way.")
        XCTAssertEqual(Destination.quickWayText(metres: 650), "650 m · 8 min. No areas to avoid on the way.")
    }
}
