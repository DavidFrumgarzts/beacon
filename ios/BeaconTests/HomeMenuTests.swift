import XCTest
@testable import Beacon

// Home's bar and drawers (the same layout as web/live `home`): one drawer at a time, and nothing the old
// Home sheet could open is missing from More.
final class HomeMenuTests: XCTestCase {
    func testTappingATabOpensItAndTappingItAgainCloses() {
        XCTAssertEqual(HomeDrawer.afterTap(.help, open: nil), .help)
        XCTAssertNil(HomeDrawer.afterTap(.help, open: .help))
        XCTAssertEqual(HomeDrawer.afterTap(.more, open: .help), .more)   // only one at a time
        XCTAssertNil(HomeDrawer.afterTap(.more, open: .more))
    }

    func testMoreListsEverythingElseHomeCanOpen() {
        let items = HomeMenu.more(savedHotel: nil, hasContacts: true)
        XCTAssertEqual(items.map(\.row), [.safeWalk, .hotel, .scams, .contacts])
        XCTAssertEqual(items.map(\.label), ["Safe walk", "Check your hotel", "Scams here", "Who gets your SOS"])
        XCTAssertEqual(HomeMenu.more(savedHotel: nil, hasContacts: true, showAi: true).map(\.row), [.safeWalk, .hotel, .scams, .ai, .contacts])
    }

    func testMoreShowsTheSavedHotelAndTheWalkBeingWorkedOut() {
        let items = HomeMenu.more(savedHotel: "Hotel Lapa", hasContacts: false, planning: "Finding the streets…")
        XCTAssertEqual(items.map(\.label), ["Finding the streets…", "Hotel Lapa", "Scams here", "Add who gets your SOS"])
        XCTAssertEqual(HomeMenu.more(savedHotel: "", hasContacts: true)[1].label, "Check your hotel")
    }

    func testPlaceCardLines() throws {
        let here = GeoPoint(lat: 41.8960, lng: -87.6350)
        let open = SafePlace(name: "18th District", kind: "police", lat: 41.9000, lng: -87.6350, open24h: true, note: "Front desk speaks English")
        let closed = SafePlace(name: "St. Mary Clinic", kind: "hospital", lat: 41.8965, lng: -87.6350, open24h: false, opensHour: 8, closesHour: 18)
        let pick = try XCTUnwrap(SafePlacePicker.pick(here: here, places: [open, closed], hour: 23))
        XCTAssertEqual(HomeMenu.placeTitle(pick), "18th District · \(NearbyFeed.distance(pick.meters))")
        XCTAssertEqual(HomeMenu.placeDetail(pick), "Police · open 24 hours")
        XCTAssertEqual(HomeMenu.placeExtra(pick), "Front desk speaks English. St. Mary Clinic is closer but closed now.")

        let plain = try XCTUnwrap(SafePlacePicker.pick(here: here, places: [SafePlace(name: "Pharmacy", kind: "pharmacy", lat: 41.897, lng: -87.635, open24h: false, opensHour: 8, closesHour: 24)], hour: 23))
        XCTAssertEqual(HomeMenu.placeDetail(plain), "Pharmacy · open now")
        XCTAssertEqual(HomeMenu.placeExtra(plain), "")
        let allDay = try XCTUnwrap(SafePlacePicker.pick(here: here, places: [SafePlace(name: "Walgreens", kind: "pharmacy", lat: 41.897, lng: -87.635, open24h: true, note: "24/7")], hour: 23))
        XCTAssertEqual(HomeMenu.placeExtra(allDay), "")   // "open 24 hours" already says it
    }
}
