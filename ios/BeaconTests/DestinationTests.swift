import XCTest
@testable import Beacon

// A place or an address typed into Ask Beacon. Mirrors web/tests/destination.test.js, plus the iOS-only pieces
// (the "might be a place" check, the sentences, and starting both ends of a route on the main streets).
final class DestinationTests: XCTestCase {
    func testTakesAStreetAddress() {
        XCTAssertEqual(Destination.from("233 S Wacker Dr"), "233 S Wacker Dr")
        XCTAssertEqual(Destination.from("Rua Augusta 120"), "Rua Augusta 120")
    }

    func testTakesDirectionsToAndTakeMeTo() {
        XCTAssertEqual(Destination.from("Directions to Millennium Park"), "Millennium Park")
        XCTAssertEqual(Destination.from("how do I get to the Art Institute?"), "Art Institute")
        XCTAssertEqual(Destination.from("take me to Union Station"), "Union Station")
    }

    func testLeavesQuestionsAndTheWayBackAlone() {
        XCTAssertNil(Destination.from("Where can I get help?"))
        XCTAssertNil(Destination.from("Is 5th street safe"))
        XCTAssertNil(Destination.from("way to my hotel"))
        XCTAssertNil(Destination.from("I think I'm being followed"))
    }

    func testUnderstandsEverydayWording() {
        XCTAssertEqual(Destination.from("how to get to Navy Pier"), "Navy Pier")
        XCTAssertEqual(Destination.from("I want to go to Willis Tower"), "Willis Tower")
        XCTAssertEqual(Destination.from("where is the Art Institute?"), "Art Institute")
        XCTAssertEqual(Destination.from("walk me to Union Station"), "Union Station")
        XCTAssertEqual(Destination.from("I\u{2019}m going to Willis Tower"), "Willis Tower") // the iPhone keyboard's apostrophe
    }

    func testStillLeavesHelpQuestionsAlone() {
        XCTAssertNil(Destination.from("where is the nearest hospital"))
        XCTAssertNil(Destination.from("show me the areas to avoid"))
    }

    func testAFewWordsMightBeAPlace() {
        XCTAssertTrue(Destination.mightBePlace("Navy Pier"))
        XCTAssertTrue(Destination.mightBePlace("Art Institute of Chicago"))
        XCTAssertFalse(Destination.mightBePlace("Is this area OK now?"))
        XCTAssertFalse(Destination.mightBePlace("Where can I get help?"))
        XCTAssertFalse(Destination.mightBePlace("I think I'm being followed"))
        XCTAssertFalse(Destination.mightBePlace("What's the emergency number"))
        XCTAssertFalse(Destination.mightBePlace("hello"))
        XCTAssertFalse(Destination.mightBePlace("the long way round by the river and the old bridge"))
        XCTAssertEqual(Destination.bare("Navy Pier?! "), "Navy Pier")
    }

    func testKnowsWhenBeaconGaveUp() {
        XCTAssertTrue(Destination.gaveUp(Destination.nothingSaved(police: "911")))
        XCTAssertTrue(Destination.gaveUp("I don\u{2019}t have that saved."))
        XCTAssertFalse(Destination.gaveUp("Police: 911. Ambulance: 911."))
    }

    func testSentences() {
        XCTAssertEqual(Destination.nothingSaved(police: "911"), "I don't have that saved. Type a place or an address and I'll show the way there. In an emergency, call 911.")
        XCTAssertEqual(Destination.tooFar("O'Hare", metres: 25_300), "O'Hare is 25.3 km away, too far for a walking route. Beacon's routes are for walking.")
        XCTAssertEqual(Destination.notFound("Nvy Pir"), "I couldn't find \"Nvy Pir\" on the map. Try the full address with the city.")
    }

    // A place tapped on the map: its name, and what stops the route before the map servers are asked.
    func testTappedPlace() {
        XCTAssertEqual(Destination.tappedName(" Navy\nPier  "), "Navy Pier")
        XCTAssertNil(Destination.tappedName(nil))
        XCTAssertNil(Destination.tappedName("  "))
        let here = GeoPoint(lat: 41.896, lng: -87.635), near = GeoPoint(lat: 41.8917, lng: -87.6086), far = GeoPoint(lat: 41.9742, lng: -87.9073)
        XCTAssertNil(Destination.tapProblem(name: "Navy Pier", from: here, to: near, online: true))
        XCTAssertEqual(Destination.tapProblem(name: "Navy Pier", from: nil, to: near, online: true), Destination.noLocation)
        XCTAssertEqual(Destination.tapProblem(name: "Navy Pier", from: here, to: near, online: false), Destination.offline)
        XCTAssertEqual(Destination.tapProblem(name: "O'Hare", from: here, to: far, online: true),
                       Destination.tooFar("O'Hare", metres: Int(here.meters(to: far))))
    }

    private func route(metres: Int, minutes: Int, danger: Int = 0) -> WalkRouter.Route {
        WalkRouter.Route(path: [], metres: metres, minutes: minutes, dangerMetres: danger, steps: [], quiet: .init())
    }

    func testWayText() {
        XCTAssertEqual(Destination.wayText(route(metres: 2900, minutes: 36), fastest: route(metres: 2900, minutes: 36)), "2.9 km · 36 min on busy, lit streets.")
        XCTAssertEqual(Destination.wayText(route(metres: 2900, minutes: 36), fastest: route(metres: 2400, minutes: 30, danger: 200)),
                       "2.9 km · 36 min on busy, lit streets. 6 min longer than the fastest way, and it stays on busier streets. It goes around the areas to avoid.")
        // No way around: it says so, and never "busy, lit streets".
        XCTAssertEqual(Destination.wayText(route(metres: 900, minutes: 11, danger: 150), fastest: route(metres: 900, minutes: 11, danger: 150)),
                       "900 m · 11 min. There's no way around it: this route goes through an area to avoid for 150 m. Stay on the main road and keep your phone ready.")
    }

    func testSearchStaysNearHer() throws {
        let here = GeoPoint(lat: 41.896, lng: -87.635)
        let near = try XCTUnwrap(Destination.searchURL("Navy Pier", near: here, city: "Chicago", nearOnly: true)?.absoluteString)
        XCTAssertTrue(near.contains("viewbox=-87.88500,42.14600,-87.38500,41.64600"))
        XCTAssertTrue(near.contains("bounded=1"))
        XCTAssertTrue(near.hasSuffix("q=Navy%20Pier"))
        let wide = try XCTUnwrap(Destination.searchURL("Navy Pier", near: here, city: "Chicago", nearOnly: false)?.absoluteString)
        XCTAssertFalse(wide.contains("bounded"))
        XCTAssertTrue(wide.hasSuffix("q=Navy%20Pier,%20Chicago"))
    }

    // An address on a bit of path joined to nothing (a courtyard): both ends move to the main streets, so there is a way.
    func testBothEndsStartOnTheMainStreets() throws {
        func way(_ name: String, _ points: [(Double, Double)]) -> OsmElement {
            OsmElement(type: "way", lat: nil, lon: nil, center: nil, tags: ["highway": "residential", "name": name], geometry: points.map { OsmElement.Point(lat: $0.0, lon: $0.1) })
        }
        let g = WalkRouter.buildGraph([way("Main Street", [(0, 0), (0, 0.001), (0, 0.002), (0, 0.003)]), way("Courtyard", [(0.0001, 0.0029), (0.0001, 0.00295)])])
        let from = [0.0, 0.0], to = [0.0001, 0.00295]
        XCTAssertNil(WalkRouter.route(g, from: from, to: to))   // the courtyard isn't joined to the street
        let ends = try XCTUnwrap(WalkRouter.onMainStreets(g, [from, to]))
        XCTAssertEqual(ends, [[0, 0], [0, 0.003]])
        XCTAssertEqual(try XCTUnwrap(WalkRouter.route(g, from: ends[0], to: ends[1])).path.count, 4)
        XCTAssertNil(WalkRouter.onMainStreets(WalkRouter.Graph(), [from]))
    }
}
