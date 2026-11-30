import XCTest
@testable import Beacon

// Any city: the same cases as web/tests/unsafe.test.js, walkroute.test.js, places-dedupe.test.js,
// arearesearch.test.js and alerts.test.js, so iPhone and web agree.
final class CityTests: XCTestCase {
    private let nyc = CrimeData.Meta(source: "https://data.cityofnewyork.us/x")
    private func pile(_ lat: Double, _ lng: Double, _ n: Int, _ kind: String = "robbery", _ street: String = "") -> [CrimeData.Incident] {
        Array(repeating: CrimeData.Incident(lat: lat, lng: lng, kind: kind, street: street), count: n)
    }
    private var background: [CrimeData.Incident] {
        (0..<60).map { i in CrimeData.Incident(lat: 40.70 + Double(i % 10) * 0.003, lng: -74.0 + Double(i / 10) * 0.004, kind: "theft") }
    }

    // MARK: red zones from police data

    func testBusyCellBecomesAZoneThatSaysWhyWhereFromAndWhen() {
        let zones = Hotspots.hotspots(background + pile(40.7581, -73.9856, 12) + pile(40.7581, -73.9856, 3, "assault"), meta: nyc)
        XCTAssertEqual(zones.count, 1)
        let z = zones[0]
        XCTAssertTrue(Hotspots.inZone([40.7581, -73.9856], z))
        XCTAssertEqual(z.count, 15)
        XCTAssertEqual(z.why, "12 robberies and 3 assaults reported here at night in the last 12 months.")
        XCTAssertEqual(z.name, "Busy for street crime at night")
        XCTAssertEqual(z.origin, "Police data")
        XCTAssertEqual(z.sources.first?.url, nyc.source)
        XCTAssertEqual([z.fromHour, z.toHour], [18, 6])
    }

    func testNeedsAtLeastFiveReports() {
        XCTAssertTrue(Hotspots.hotspots(background + pile(40.7581, -73.9856, 4), meta: nyc).isEmpty)
    }

    func testOnlyTheTopFivePercentWhenEveryCellIsBusy() {
        let busy = (0..<100).flatMap { i in pile(40.70 + Double(i % 10) * 0.003, -74.0 + Double(i / 10) * 0.004, 6) }
        let zones = Hotspots.hotspots(busy + pile(40.7581, -73.9856, 30), meta: nyc)
        XCTAssertEqual(zones.count, 1)
        XCTAssertTrue(Hotspots.inZone([40.7581, -73.9856], zones[0]))
    }

    func testTouchingCellsMergeFarOnesStayApart() {
        let zones = Hotspots.hotspots(background + pile(40.7581, -73.9856, 10) + pile(40.7593, -73.9856, 10) + pile(40.7700, -73.9600, 9), meta: nyc)
        XCTAssertEqual(zones.count, 2)
        XCTAssertEqual(zones[0].count, 20)
        XCTAssertEqual(zones[0].rings.count, 2)
        // The outline of two touching squares has 6 edges (the shared one cancels out).
        XCTAssertEqual(Hotspots.outline(zones[0]).count, 6)
    }

    func testNamedAfterItsMostReportedStreetInTheUK() {
        let zones = Hotspots.hotspots(background + pile(51.5048, -0.0879, 8, "theft", "Borough High Street"), meta: CrimeData.Meta(period: "last 3 months", night: false))
        XCTAssertEqual(zones[0].name, "Around Borough High Street")
        XCTAssertEqual(zones[0].why, "8 street thefts reported here in the last 3 months.")
    }

    private func box(_ lat: Double, _ lng: Double, _ d: Double = 0.001) -> [[Double]] { [[lat - d, lng - d], [lat - d, lng + d], [lat + d, lng + d], [lat + d, lng - d]] }

    func testZonesToShowWithinAWalkOrOnTheRoute() {
        let her = [40.75, -73.99]
        let near = AvoidArea(id: "near", name: "Near", why: "", origin: "Police data", rings: [box(40.759, -73.99)])
        let far = AvoidArea(id: "far", name: "Far", why: "", origin: "Police data", rings: [box(40.786, -73.99)])
        XCTAssertEqual(Hotspots.zonesToShow([near, far], at: her).map(\.id), ["near"])
        let back = [her, [40.77, -73.99], [40.79, -73.99]]
        XCTAssertEqual(Hotspots.zonesToShow([near, far], at: her, lines: [back]).map(\.id), ["near", "far"])
    }

    func testCrossesSeesASegmentThroughAZone() {
        let z = AvoidArea(id: "z", name: "Z", why: "", origin: "Police data", rings: [box(40.75, -73.99)])
        XCTAssertTrue(Hotspots.crosses([[40.75, -73.995], [40.75, -73.985]], z))
        XCTAssertFalse(Hotspots.crosses([[40.76, -73.995], [40.76, -73.985]], z))
    }

    func testRouteCardLines() {
        let z = AvoidArea(id: "z", name: "Around The Cut", why: "", origin: "Police data", rings: [box(40.75, -73.99)])
        let through = WalkRouter.Route(path: [[40.75, -73.995], [40.75, -73.985]], metres: 800, minutes: 10, dangerMetres: 0, steps: [], quiet: .init())
        let around = WalkRouter.Route(path: [[40.76, -73.995], [40.76, -73.985]], metres: 900, minutes: 11, dangerMetres: 0, steps: [], quiet: .init(unlit: 50, underpass: 0, park: 60))
        XCTAssertEqual(Hotspots.zoneLine(safe: through, fastest: through, zones: [z]), "Passes a red zone from police data (The Cut).")
        XCTAssertEqual(Hotspots.zoneLine(safe: around, fastest: through, zones: [z]), "Goes around a red zone from police data.")
        XCTAssertEqual(Hotspots.quietNote(around), "Part of this route is unlit footpath and a path through a park, quiet after dark.")
        XCTAssertEqual(Hotspots.quietNote(through), "")
    }

    // MARK: crime data adapters

    func testSourceForEachCity() {
        XCTAssertEqual(CrimeData.sourceFor([40.758, -73.9855]), "nyc")
        XCTAssertEqual(CrimeData.sourceFor([41.88, -87.63]), "chicago")
        XCTAssertEqual(CrimeData.sourceFor([37.78, -122.41]), "sf")
        XCTAssertEqual(CrimeData.sourceFor([47.61, -122.33]), "seattle")
        XCTAssertEqual(CrimeData.sourceFor([51.5, -0.12], countryCode: "gb"), "uk")
        XCTAssertNil(CrimeData.sourceFor([53.35, -6.26], countryCode: "ie")) // Dublin is inside the UK box
        XCTAssertNil(CrimeData.sourceFor([-22.91, -43.18], countryCode: "br"))
    }

    func testLastMonthsAndUkRows() {
        XCTAssertEqual(CrimeData.lastMonths("2026-02"), ["2026-02", "2026-01", "2025-12"])
        let rows: [[String: Any]] = [
            ["category": "robbery", "location": ["latitude": "51.5", "longitude": "-0.1", "street": ["name": "On or near The Cut"]]],
            ["category": "theft-from-the-person", "location": ["latitude": "51.5", "longitude": "-0.1", "street": ["name": "On or near Nightclub"]]],
            ["category": "robbery", "location": ["latitude": "0", "longitude": "0"]],
        ]
        XCTAssertEqual(CrimeData.parseUk(rows), [.init(lat: 51.5, lng: -0.1, kind: "robbery", street: "The Cut"), .init(lat: 51.5, lng: -0.1, kind: "theft", street: "")])
    }

    func testNycRowsAndURLs() {
        XCTAssertEqual(CrimeData.parseNyc([["latitude": "40.7", "longitude": "-73.9", "ofns_desc": "FELONY ASSAULT"], ["latitude": "x"]]), [.init(lat: 40.7, lng: -73.9, kind: "assault")])
        let urls = CrimeData.nycURLs(box: [40.7, -74.0, 40.8, -73.9], since: Date(timeIntervalSince1970: 1_767_225_600)) // 2026-01-01
        XCTAssertEqual(urls.count, 2)
        let decoded = urls[0].absoluteString.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? ""
        XCTAssertTrue(decoded.contains("latitude between 40.7 and 40.8 AND longitude between -74.0 and -73.9 AND cmplnt_fr_dt>='2026-01-01'"), decoded)
    }

    // MARK: the walking router

    private func way(_ name: String, _ hw: String, _ pts: [(Double, Double)], lit: String? = nil) -> OsmElement {
        var tags = ["highway": hw, "name": name]
        if let lit { tags["lit"] = lit }
        return OsmElement(type: "way", tags: tags, geometry: pts.map { .init(lat: $0.0, lon: $0.1) })
    }

    func testSafeRouteGoesAroundAnAreaToAvoid() {
        // A square of streets: straight along the south side, or around by the north side.
        let ways = [
            way("South Street", "residential", [(40.0, -74.0), (40.0, -73.99)]),
            way("West Street", "residential", [(40.0, -74.0), (40.004, -74.0)]),
            way("North Street", "residential", [(40.004, -74.0), (40.004, -73.99)]),
            way("East Street", "residential", [(40.004, -73.99), (40.0, -73.99)]),
        ]
        let avoid = [box(40.0, -73.995, 0.0005)]
        let g = WalkRouter.buildGraph(ways, avoid: avoid)
        let fastest = WalkRouter.route(g, from: [40.0, -74.0], to: [40.0, -73.99], mode: .fastest)!
        let safe = WalkRouter.route(g, from: [40.0, -74.0], to: [40.0, -73.99], mode: .safe)!
        XCTAssertGreaterThan(fastest.dangerMetres, 0)
        XCTAssertEqual(safe.dangerMetres, 0)
        XCTAssertEqual(safe.steps.map(\.name), ["West Street", "North Street", "East Street"])
        XCTAssertEqual(safe.minutes, Int((Double(safe.metres) / 80).rounded()))
    }

    func testStreetRules() {
        XCTAssertFalse(WalkRouter.walkable(["highway": "motorway"]))
        XCTAssertFalse(WalkRouter.walkable(["highway": "residential", "access": "private"]))
        XCTAssertTrue(WalkRouter.walkable(["highway": "residential", "access": "private", "foot": "yes"]))
        XCTAssertLessThan(WalkRouter.safetyFactor(["highway": "primary", "lit": "yes"]), WalkRouter.safetyFactor(["highway": "footway", "lit": "no"]))
        XCTAssertEqual(WalkRouter.quietBits(["highway": "footway", "lit": "no"]), 1)
        XCTAssertEqual(WalkRouter.quietBits(["highway": "footway", "tunnel": "yes", "lit": "yes"]), 2)
        XCTAssertEqual(WalkRouter.quietBits(["highway": "path"], inPark: true), 1 | 4)
        XCTAssertEqual(WalkRouter.directionTo([40, -74], [40.01, -74]).compass, "N")
    }

    // MARK: places and the city

    private func place(_ name: String, _ kind: String, _ lat: Double, _ lng: Double) -> SafePlace { SafePlace(name: name, kind: kind, lat: lat, lng: lng, open24h: true) }

    func testOneEachDropsASecondStationWithin150m() {
        let out = CityPlaces.oneEach([place("Police Thana Manak Chowk", "police", 26.9231805, 75.8275598), place("policr thana manak chowk", "police", 26.9224223, 75.8271042)])
        XCTAssertEqual(out.map(\.name), ["Police Thana Manak Chowk"])
        let kept = CityPlaces.oneEach([place("A", "police", 26.92, 75.82), place("B", "hospital", 26.92, 75.82), place("C", "police", 26.93, 75.82)])
        XCTAssertEqual(kept.map(\.name), ["A", "B", "C"])
    }

    func testNearestPerKindAndNeverFromTheCityShesLeft() {
        let at = GeoPoint(lat: 26.92, lng: 75.82)
        let list = [place("far H", "hospital", 26.99, 75.82), place("near H", "hospital", 26.921, 75.82), place("mid H", "hospital", 26.93, 75.82), place("P", "police", 26.95, 75.82)]
        XCTAssertEqual(CityPlaces.nearestPerKind(list, at: at, n: 2).map(\.name).sorted(), ["P", "mid H", "near H"])
        let rio = GeoPoint(lat: -22.9105, lng: -43.1825)
        XCTAssertNil(CityPlaces.nearest([place("Barzilai Medical Center", "hospital", 31.6630, 34.5570)], at: rio))
        XCTAssertEqual(CityPlaces.nearest([place("Barzilai Medical Center", "hospital", 31.6630, 34.5570), place("5º DP", "police", -22.9120, -43.1830)], at: rio)?.name, "5º DP")
    }

    func testCityNames() {
        XCTAssertEqual(CityPlaces.cleanCity("Município do Rio de Janeiro"), "Rio de Janeiro")
        XCTAssertEqual(CityPlaces.cleanCity("Jaipur Municipal Corporation"), "Jaipur")
        XCTAssertEqual(CityPlaces.cityName(address: ["city": "City of New York", "country_code": "us"], at: GeoPoint(lat: 40.68, lng: -73.94)), "New York")
        XCTAssertEqual(CityPlaces.cityName(address: ["town": "Lisboa", "country_code": "pt"], at: GeoPoint(lat: 38.7, lng: -9.1)), "Lisboa")
    }

    // MARK: researched areas and alerts

    func testAreaResearchEvery14DaysAndAfterAFailureAnHour() {
        let now = 1_000_000_000_000.0, day = AreaResearch.day
        XCTAssertFalse(AreaResearch.needsResearch(nil, now: now, online: false))
        XCTAssertTrue(AreaResearch.needsResearch(nil, now: now, online: true))
        XCTAssertFalse(AreaResearch.needsResearch(.init(savedAt: 0, triedAt: now - 1_800_000), now: now, online: true))
        XCTAssertTrue(AreaResearch.needsResearch(.init(savedAt: 0, triedAt: now - 3_700_000), now: now, online: true))
        XCTAssertFalse(AreaResearch.needsResearch(.init(savedAt: now - 13 * day), now: now, online: true))
        XCTAssertTrue(AreaResearch.needsResearch(.init(savedAt: now - 15 * day), now: now, online: true))
    }

    func testPartialAnswerIsShownButAskedAgainInAnHour() {
        let now = 2_000_000_000_000.0
        let old = AreaResearch.Saved(savedAt: 5, areas: [AvoidArea(id: "a", name: "A", why: "", origin: "Reported online", rings: [box(1, 1)])])
        let partialEmpty = AreaResearch.afterAnswer(old, areas: [], partial: true, now: now)
        XCTAssertEqual(partialEmpty.savedAt, 5); XCTAssertEqual(partialEmpty.areas.map(\.id), ["a"])
        let full = AreaResearch.afterAnswer(old, areas: [], partial: false, now: now)
        XCTAssertEqual(full.savedAt, now); XCTAssertTrue(full.areas.isEmpty)
        XCTAssertEqual(AreaResearch.key("Rio de Janeiro"), "beacon.areas.rio-de-janeiro")
    }

    func testResearchedAreasFromTheCloudFunction() {
        let raw: [[String: Any]] = [["id": "lapa", "name": "Lapa side streets", "why": "Robberies after the bars close.", "fromHour": 23, "toHour": 5, "official": true,
                                     "sources": [["url": "https://example.org", "site": "Gov", "type": "official", "quote": "avoid at night"]], "ring": box(-22.91, -43.18)],
                                    ["name": "No ring"]]
        let areas = AvoidArea.researched(raw)
        XCTAssertEqual(areas.count, 1)
        XCTAssertEqual(areas[0].hoursText, "11 pm to 5 am")
        XCTAssertTrue(areas[0].activeAt(2)); XCTAssertFalse(areas[0].activeAt(12))
        XCTAssertEqual(AreaAlerts.warningZones(areas).count, 1)
    }

    func testOnlyReviewedOfficialOrHerOwnAreasMayAlertNeverPoliceData() {
        let ring = box(40.0, -74.0)
        let police = AvoidArea(id: "p", name: "P", why: "", origin: "Police data", rings: [ring])
        let travelers = AvoidArea(id: "t", name: "T", why: "", origin: "Reported online", rings: [ring], official: false)
        let official = AvoidArea(id: "o", name: "O", why: "", origin: "Reported online", rings: [ring], official: true)
        let team = AvoidArea(id: "b", name: "B", why: "", origin: "Beacon's list", rings: [ring])
        XCTAssertEqual(AreaAlerts.textable([police, travelers, official, team]).map(\.id), ["o", "b"])
        var last: [String: Millis] = [:]
        let first = AreaAlerts.dangerAlerts(at: GeoPoint(lat: 40, lng: -74), areas: [police, official], wasInside: [], lastAlerted: &last, now: 10_000_000)
        XCTAssertEqual(first.alert.map(\.id), ["o"])
        let again = AreaAlerts.dangerAlerts(at: GeoPoint(lat: 40, lng: -74), areas: [police, official], wasInside: [], lastAlerted: &last, now: 10_000_000 + 60_000)
        XCTAssertTrue(again.alert.isEmpty) // not twice within an hour
    }

    // web/tests/areas.test.js "areaLines"
    func testAreaLinesPutTheOneSheIsInsideFirstThenTheNearest() {
        func sq(_ lat: Double, _ lng: Double, _ d: Double = 0.001) -> [[Double]] { [[lat, lng], [lat, lng + d], [lat + d, lng + d], [lat + d, lng]] }
        let areas = [("Far Park", sq(41.9, -87.6)), ("Near Square", sq(41.881, -87.63)), ("Here Street", sq(41.8776, -87.6303))]
            .map { AvoidArea(id: $0.0, name: $0.0, why: "", origin: AvoidArea.reportedOnline, rings: [$0.1]) }
        let lines = AvoidArea.lines(areas, at: GeoPoint(lat: 41.8781, lng: -87.6298))
        XCTAssertEqual(lines[0], "Here Street: you are inside it now")
        XCTAssertNotNil(lines[1].range(of: #"^Near Square: \d+ m away$"#, options: .regularExpression), lines[1])
        XCTAssertNotNil(lines[2].range(of: #"^Far Park: \d\.\d km away$"#, options: .regularExpression), lines[2])
        XCTAssertEqual(AvoidArea.lines(areas, at: nil, max: 2), ["Far Park", "Near Square"])
        XCTAssertEqual(AvoidArea.lines([], at: GeoPoint(lat: 1, lng: 1)), [])
    }

    func testAskBeaconHearsTheResearchedAreas() {
        let pack = PackStore.bundled()
        XCTAssertFalse(AskBeaconPrompt.build(question: "q", pack: pack, here: nil, hour: 22).contains("Areas to avoid at night here"))
        XCTAssertTrue(AskBeaconPrompt.build(question: "q", pack: pack, here: nil, hour: 22, areas: ["Loop: 300 m away"]).contains("Areas to avoid at night here:\n- Loop: 300 m away"))
    }

    // web/tests/places-dedupe.test.js "overpass"
    func testOverpassTakesTheFirstGoodAnswerPastAHangingServer() async {
        let started = Date()
        let found = await Overpass.firstAnswer { server in
            if server == Overpass.servers[1] { return Self.reply(#"{"elements":[{"type":"node","id":1}]}"#) }
            try? await Task.sleep(nanoseconds: 5_000_000_000) // hangs until it is cancelled
            return nil
        }
        XCTAssertEqual(found?.count, 1)
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
    }

    func testOverpassSkipsATimedOutServerButKeepsARealEmptyAnswer() async {
        let timedOut = await Overpass.firstAnswer { _ in Self.reply(#"{"elements":[],"remark":"runtime error: Query timed out"}"#) }
        XCTAssertNil(timedOut)
        let empty = await Overpass.firstAnswer { _ in Self.reply(#"{"elements":[]}"#) }
        XCTAssertEqual(empty?.count, 0)
    }

    private static func reply(_ json: String) -> OverpassReply? { try? JSONDecoder().decode(OverpassReply.self, from: Data(json.utf8)) }

    func testHelpNearNeverOffersAPlaceFromACitySheLeft() {
        let pack = PackStore.bundled().safePlaces
        let chicago = GeoPoint(lat: 41.8827, lng: -87.6278)
        let police = SafePlace(name: "1st District", kind: "police", lat: 41.883, lng: -87.63, open24h: true)
        let dayPharmacy = SafePlace(name: "Day pharmacy", kind: "pharmacy", lat: 41.8828, lng: -87.6279, open24h: false) // hours unknown: never "open now"
        XCTAssertFalse(pack.isEmpty)
        XCTAssertEqual(CityPlaces.helpNear(pack: pack, found: [police, dayPharmacy], at: chicago).map(\.name), ["1st District"])
        XCTAssertEqual(CityPlaces.helpNear(pack: pack, found: [], at: chicago), [])
        XCTAssertEqual(CityPlaces.helpNear(pack: pack, found: [police], at: nil), pack)
    }

    func testALongWalkNeverReadsAsJustThreeStreets() {
        let steps = ["A St", "B St", "C St", "D St"].map { WalkRouter.Step(name: $0, m: 100) }
        XCTAssertTrue(WalkRouter.stepsText(steps).hasSuffix("then C St 100 m, then follow the blue line."))
        XCTAssertTrue(WalkRouter.stepsText(Array(steps.prefix(3))).hasSuffix("then C St 100 m."))
    }

    func testOnlyAWalkToHerHotelIsAWayBackThatCanAlertFamily() throws {
        let start = GeoPoint(lat: 41.8827, lng: -87.6278)
        let hotel = CityService.Place(name: "Hotel", lat: 41.8960, lng: -87.6220)
        let other = CityService.Place(name: "Museum", lat: 41.8796, lng: -87.6237)
        XCTAssertNil(CityService.wayBack(from: start, to: other, hotel: hotel, now: 1))
        XCTAssertNil(CityService.wayBack(from: start, to: hotel, hotel: nil, now: 1))
        let back = try XCTUnwrap(CityService.wayBack(from: start, to: hotel, hotel: hotel, now: 1))
        let halfway = GeoPoint(lat: 41.8893, lng: -87.6249)
        XCTAssertTrue(FamilyAlertRules.shouldAlertStill(trip: back, at: halfway, minutes: 6, now: 60_000, alertedThisStop: false))
        XCTAssertFalse(FamilyAlertRules.shouldAlertStill(trip: back, at: hotel.point, minutes: 6, now: 60_000, alertedThisStop: false))
    }

    func testWalkNoteNeverGoesToTheCloud() {
        XCTAssertEqual(WalkNote.feature.mode, .onlyOnDevice)
        XCTAssertEqual(AiFeatures.named("walkNote")?.name, "Safe walk note")
    }
}
