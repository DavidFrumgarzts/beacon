import XCTest
@testable import Beacon

// The pack must load from the shared fixture, ignore fields it doesn't know and fill in missing optional ones.
final class SafetyPackTests: XCTestCase {
    func testLoadsTheSharedRioFixture() throws {
        let pack = try Repo.rioPack()
        XCTAssertEqual(pack.city, "Rio de Janeiro")
        XCTAssertEqual(pack.police, "190")
        XCTAssertEqual(pack.safePlaces.first?.name, "5º DP police station")
        XCTAssertEqual(pack.zones.first { $0.level == .avoid }?.name, "Rua dos Inválidos")
        XCTAssertEqual(pack.localPhrases.count, 4)
    }

    func testTheBundledPackIsTheSharedFixtureOnRealStreets() throws {
        let shared = try Repo.rioPack()
        var bundled = PackStore.bundled()
        XCTAssertEqual(Set(shared.zones.map(\.name)), Set(RioStreets.outlines.keys)) // a renamed zone would keep its drawn shape
        for i in bundled.zones.indices {
            XCTAssertNotEqual(bundled.zones[i].polygon, shared.zones[i].polygon)
            bundled.zones[i].polygon = shared.zones[i].polygon
        }
        XCTAssertEqual(Set(shared.safePlaces.map(\.name)), Set(RioStreets.places.keys))
        for i in bundled.safePlaces.indices {
            bundled.safePlaces[i].lat = shared.safePlaces[i].lat
            bundled.safePlaces[i].lng = shared.safePlaces[i].lng
        }
        XCTAssertEqual(bundled, shared) // only the shapes and the places' points differ
    }

    func testTheRedZoneIsOnRuaDosInvalidosNotAvenidaGomesFreire() throws {
        let red = try XCTUnwrap(PackStore.bundled().zones.first { $0.level == .avoid })
        XCTAssertTrue(ZoneChecker.isInside(GeoPoint(lat: -22.91015, lng: -43.18540), polygon: red.polygon))
        XCTAssertFalse(ZoneChecker.isInside(GeoPoint(lat: -22.91026, lng: -43.18409), polygon: red.polygon))
    }

    func testThePlacesToGetHelpAreWhereOpenStreetMapHasThem() throws {
        let start = GeoPoint(lat: -22.9095, lng: -43.18421), places = PackStore.bundled().safePlaces
        let pick = try XCTUnwrap(SafePlacePicker.pick(here: start, places: places, hour: 1))
        XCTAssertEqual(pick.place.name, "5º DP police station")
        XCTAssertLessThan(pick.meters, 70) // the drawn map's point was about 520 m away
        let hospital = try XCTUnwrap(places.first { $0.kind == "hospital" })
        XCTAssertLessThan(hospital.point.meters(to: GeoPoint(lat: -22.911445, lng: -43.1878489)), 5)
        // OpenStreetMap's own pin for the same station is dropped, so it shows once.
        let osm = SafePlace(name: "5º DP - Mem de Sá", kind: "police", lat: -22.9100202, lng: -43.184346, open24h: true)
        XCTAssertFalse(CityPlaces.helpNear(pack: places, found: [osm], at: start).contains { $0.name == osm.name })
    }

    // docs/demo/lapa-walk-iphone: warned about the red zone at the start, but the walk never goes near it.
    func testTheIPhoneDemoWalkStaysAwayFromTheRedZone() throws {
        let zones = PackStore.bundled().zones
        let red = try XCTUnwrap(zones.first { $0.level == .avoid })
        let csv = try XCTUnwrap(String(data: Repo.data("docs/demo/lapa-walk-iphone.csv"), encoding: .utf8))
        let walk = csv.split(separator: "\n").dropFirst().map { line in line.split(separator: ",").compactMap { Double($0) } }
        XCTAssertGreaterThan(walk.count, 40)
        for p in walk {
            XCTAssertEqual(p.count, 2)
            XCTAssertGreaterThan(ZoneChecker.distanceToZone(GeoPoint(lat: p[0], lng: p[1]), red), 90)
        }
        XCTAssertEqual(ZoneChecker.redZoneAhead(GeoPoint(lat: walk[0][0], lng: walk[0][1]), zones: zones, hour: 1)?.name, red.name)
    }

    func testUnknownFieldsAreIgnoredAndMissingOnesGetDefaults() throws {
        let json = """
        {"city":"X","country":"Y","police":"1","ambulance":"2","futureField":{"a":1},
         "safePlaces":[{"name":"P","kind":"police","lat":1,"lng":2,"open24h":false,"somethingNew":true}],
         "zones":[{"name":"Z","level":"Avoid","polygon":[[0,0],[0,1],[1,1]]}]}
        """
        let pack = try JSONDecoder().decode(SafetyPack.self, from: Data(json.utf8))
        XCTAssertEqual(pack.embassyName, "")
        XCTAssertEqual(pack.localPhrases, [])
        XCTAssertEqual(pack.safePlaces[0].opensHour, 0)
        XCTAssertEqual(pack.safePlaces[0].closesHour, 24)
        XCTAssertEqual(pack.zones[0].riskyToHour, 24)
        XCTAssertEqual(pack.zones[0].reasons, [])
        XCTAssertFalse(pack.placesFromOsm)
    }
}
