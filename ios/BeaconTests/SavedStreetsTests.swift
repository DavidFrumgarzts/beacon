import XCTest
@testable import Beacon

// Routes with no connection: the streets saved on the phone, around the red areas, and never a made-up route.
final class SavedStreetsTests: XCTestCase {
    private let lat = 41.30, lng = -72.93, step = 0.001   // about 111 m by 84 m
    private func at(_ row: Int, _ col: Int) -> GeoPoint { GeoPoint(lat: lat + Double(row) * step, lng: lng + Double(col) * step) }
    private func list(_ p: GeoPoint) -> [Double] { [p.lat, p.lng] }

    // A grid of streets: rows and columns from..<to.
    private func grid(_ from: Int = 0, _ to: Int = 11) -> [OsmElement] {
        func way(_ name: String, _ points: [GeoPoint]) -> OsmElement {
            OsmElement(type: "way", tags: ["highway": "residential", "name": name, "surface": "asphalt"], geometry: points.map { .init(lat: $0.lat, lon: $0.lng) })
        }
        return (from..<to).flatMap { i in
            [way("Row \(i)", (from..<to).map { at(i, $0) }), way("Column \(i)", (from..<to).map { at($0, i) })]
        }
    }
    private func store() -> StreetStore { StreetStore(folder: FileManager.default.temporaryDirectory.appendingPathComponent("streets-\(UUID().uuidString)")) }

    func testAWalkFromDiskGoesAroundTheRedAreaWithNoNetwork() async throws {
        let streets = store(), middle = at(5, 5)
        let before = await streets.walk(from: at(5, 1), to: at(5, 9), avoid: [])
        XCTAssertNil(before, "nothing saved yet")
        let ok = await streets.save(grid(), box: SavedStreets.box(around: middle, radius: 1000), now: 1, keep: [])
        XCTAssertTrue(ok)

        let open = await streets.walk(from: at(5, 1), to: at(5, 9), avoid: [])
        let straight = try XCTUnwrap(open)
        XCTAssertEqual(straight.safe.dangerMetres, 0); XCTAssertEqual(straight.safe.steps.map(\.name), ["Row 5"])

        let red = [[lat + 0.0045, lng + 0.0035], [lat + 0.0045, lng + 0.0065], [lat + 0.0055, lng + 0.0065], [lat + 0.0055, lng + 0.0035]]
        let blocked = await streets.walk(from: at(5, 1), to: at(5, 9), avoid: [red])
        let around = try XCTUnwrap(blocked)
        XCTAssertEqual(around.safe.dangerMetres, 0)
        XCTAssertGreaterThan(around.safe.metres, straight.safe.metres)
        XCTAssertGreaterThan(try XCTUnwrap(around.fastest).dangerMetres, 0)
    }

    func testNoRouteIsMadeUpAcrossAGapOrOutsideTheSavedStreets() async {
        let streets = store()
        await streets.save(grid(0, 6), box: SavedStreets.box(around: at(3, 3), radius: 500), now: 1, keep: [])
        await streets.save(grid(40, 46), box: SavedStreets.box(around: at(43, 43), radius: 500), now: 2, keep: [])
        let gap = await streets.walk(from: at(2, 2), to: at(43, 43), avoid: [])
        XCTAssertNil(gap, "two saved areas that don't touch")
        let outside = await streets.walk(from: at(2, 2), to: at(20, 20), avoid: [])
        XCTAssertNil(outside, "the end isn't saved")
        XCTAssertNil(SavedStreets.walk(grid(0, 6), from: list(at(2, 2)), to: list(at(9, 9)), avoid: []), "too far from any street")
    }

    func testOverlappingAreasJoinIntoOneWalk() async throws {
        let streets = store()
        await streets.save(grid(0, 8), box: SavedStreets.box(around: at(4, 4), radius: 500), now: 1, keep: [])
        await streets.save(grid(6, 14), box: SavedStreets.box(around: at(10, 10), radius: 500), now: 2, keep: [])
        let joined = await streets.walk(from: at(2, 2), to: at(12, 12), avoid: [])
        XCTAssertGreaterThan(try XCTUnwrap(joined).safe.metres, 1500)
    }

    func testSavesAroundHerAndWhereSheStaysAndAgainBeforeSheLeavesOrAfterAMonth() {
        let here = at(0, 0), home = GeoPoint(lat: 41.40, lng: -72.93)
        let area = SavedStreets.Area(id: "a", box: SavedStreets.box(around: here, radius: 2000), savedAt: 0)
        XCTAssertEqual(SavedStreets.needed([here, home], areas: [], now: 1), here)
        XCTAssertEqual(SavedStreets.needed([here, home], areas: [area], now: 1), home)
        XCTAssertNil(SavedStreets.needed([here], areas: [area], now: 1))
        XCTAssertNotNil(SavedStreets.needed([GeoPoint(lat: here.lat + 0.016, lng: here.lng)], areas: [area], now: 1), "1.8 km away: near the edge")
        XCTAssertNotNil(SavedStreets.needed([here], areas: [area], now: SavedStreets.freshFor + 1))
        XCTAssertNotNil(SavedStreets.areas(from: here, to: at(1, 1), in: [area]), "old streets still work")
    }

    func testKeepsSixAreasNeverDroppingWhereSheStays() async {
        let streets = store(), home = GeoPoint(lat: 40, lng: -72)
        for i in 0..<9 {
            let p = GeoPoint(lat: 40 + Double(i), lng: -72)
            await streets.save(grid(0, 2), box: SavedStreets.box(around: p, radius: 1000), now: Double(i), keep: [home, p])
        }
        let left = await streets.areas()
        XCTAssertEqual(left.count, SavedStreets.keepAreas)
        XCTAssertTrue(left.contains { SavedStreets.covers($0.box, home) }, "the oldest, but where she's staying")
        await streets.save(grid(0, 2), box: SavedStreets.box(around: home, radius: 1000), now: 99, keep: [home])
        let again = await streets.areas()
        XCTAssertEqual(again.count, SavedStreets.keepAreas, "a new download of the same place replaces the old one")
    }

    func testWordsAndNamesWithNoConnection() {
        XCTAssertEqual(SavedStreets.slim(grid(0, 2)).first?.tags, ["highway": "residential", "name": "Row 0"])
        XCTAssertEqual(Destination.savedWayText([.init(name: "Elm Street", m: 200), .init(name: "York Street", m: 90)]),
                       "Made from streets saved on your phone. Elm Street \(NearbyFeed.distance(200)), then York Street \(NearbyFeed.distance(90)).")
        XCTAssertEqual(Destination.insideText("Shah's Halal"), "Shah's Halal itself is inside an area to avoid.")
        XCTAssertEqual(Destination.noStreets(online: true), Destination.busy); XCTAssertEqual(Destination.noStreets(online: false), Destination.notSaved)
        let names = ["Yale Police Department", "Hospital São João", "NHPD"]
        XCTAssertEqual(Destination.savedMatch("nhpd", in: names), 2); XCTAssertEqual(Destination.savedMatch("sao joao", in: names), 1)
        XCTAssertNil(Destination.savedMatch("pd", in: names)); XCTAssertNil(Destination.savedMatch("", in: names)); XCTAssertNil(Destination.savedMatch("Navy Pier", in: names))
    }
}
