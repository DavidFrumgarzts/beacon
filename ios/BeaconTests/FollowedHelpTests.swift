import XCTest
@testable import Beacon

// "I think I'm being followed" in Ask Beacon opens the map with the walk to a police station.
final class FollowedHelpTests: XCTestCase {
    private let here = GeoPoint(lat: -22.9095, lng: -43.18421)

    private func place(_ name: String, _ kind: String, north metres: Double, open24h: Bool = true) -> SafePlace {
        SafePlace(name: name, kind: kind, lat: here.lat + metres / 111_320, lng: here.lng, open24h: open24h, opensHour: open24h ? 0 : 9, closesHour: open24h ? 24 : 18)
    }

    func testKnowsWhenItIsHappeningNow() {
        for text in ["I think I'm being followed", "I think I\u{2019}m being followed.", "someone is following me", "A man keeps following us", "I think someone is following me"] {
            XCTAssertTrue(FollowedHelp.isFollowed(text), text)
        }
    }

    func testLeavesOtherQuestionsAlone() {
        for text in ["I'm not being followed", "What do I do if I'm being followed?", "I was being followed yesterday", "nobody is following me", "Where can I get help?", "Which streets should I follow?"] {
            XCTAssertFalse(FollowedHelp.isFollowed(text), text)
        }
    }

    func testPrefersANearbyPoliceStation() {
        let places = [place("Pharmacy", "pharmacy", north: 50), place("Station", "police", north: 400)]
        XCTAssertEqual(FollowedHelp.pick(here: here, places: places, hour: 1)?.place.name, "Station")
    }

    func testUsesTheNearestOpenPlaceWhenPoliceIsFarOrClosed() {
        let far = [place("Pharmacy", "pharmacy", north: 50), place("Station", "police", north: 1500)]
        XCTAssertEqual(FollowedHelp.pick(here: here, places: far, hour: 1)?.place.name, "Pharmacy")
        let closed = [place("Pharmacy", "pharmacy", north: 50), place("Station", "police", north: 100, open24h: false)]
        XCTAssertEqual(FollowedHelp.pick(here: here, places: closed, hour: 1)?.place.name, "Pharmacy")
    }

    func testNothingWhenNothingIsNear() {
        XCTAssertNil(FollowedHelp.pick(here: here, places: [], hour: 1))
        XCTAssertNil(FollowedHelp.pick(here: here, places: [place("Station", "police", north: 20_000)], hour: 1))
    }
}
