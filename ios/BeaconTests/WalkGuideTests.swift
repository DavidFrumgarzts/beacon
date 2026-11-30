import XCTest
@testable import Beacon

// The short route card and the walking map ("Navigate"): warnings never get lost, and nothing wrong is said.
final class WalkGuideTests: XCTestCase {
    private let lat = 41.31, lng = -72.93
    // A point this many metres north and east of the start.
    private func at(_ north: Double, _ east: Double) -> [Double] {
        [lat + north / 111_195, lng + east / (111_195 * cos(lat * .pi / 180))]
    }
    private func here(_ north: Double, _ east: Double) -> GeoPoint { let p = at(north, east); return GeoPoint(lat: p[0], lng: p[1]) }
    private func fix(_ p: GeoPoint, accuracy: Double? = 5, time: Millis = 1000) -> LocationFix { LocationFix(point: p, takenAtMillis: time, accuracyMeters: accuracy) }
    private var corner: [[Double]] { [at(0, 0), at(200, 0), at(200, 300)] }   // 200 m north, then 300 m east

    private func square(_ north: Double, _ east: Double, police: Bool = false) -> AvoidArea {
        AvoidArea(id: "a", name: police ? "Around Elm Street" : "Elm", why: "", origin: police ? AvoidArea.policeData : AvoidArea.markedByYou,
                  rings: [[at(north - 20, east - 20), at(north - 20, east + 20), at(north + 20, east + 20), at(north + 20, east - 20)]], fromHour: 0, toHour: 24)
    }
    private func route(danger: Int = 0) -> WalkRouter.Route {
        .init(path: corner, metres: 500, minutes: 6, dangerMetres: danger, steps: [], quiet: .init())
    }
    private func walk(metres: Int = 500, name: String = "Davenport College", note: String = "") -> CityService.Walk {
        .init(to: .init(name: name, lat: 41.31, lng: -72.93), path: corner, metres: metres, minutes: 6, zoneLine: "", risks: .none, quietNote: "", stepsText: "",
              avoidedAreas: 0, note: note, ranOnDevice: nil)
    }

    // MARK: warnings

    func testEveryWarningShowsAndNoneHidesAnother() {
        let through = "No way around it: 150 m through an area to avoid.", inside = "Davenport itself is inside an area to avoid."
        let police = "Passes a red zone from police data (Elm Street)."
        for danger in [0, 150] { for placeInside in [false, true] { for zone in [nil, police] {
            let lines = WalkRisks(dangerMetres: danger, placeInside: placeInside, policeZone: zone).warnings("Davenport")
            XCTAssertEqual(lines, (danger > 0 ? [through] : []) + (placeInside ? [inside] : []) + (zone.map { [$0] } ?? []))
            XCTAssertFalse(lines.joined().lowercased().contains("safe"))
        } } }
        XCTAssertEqual(WalkRisks.none.warnings("Davenport"), [])
        XCTAssertEqual(WalkRisks(dangerMetres: 1, placeInside: false, policeZone: nil).warnings("X").count, 1, "even one metre")
    }

    func testRisksComeFromTheRouteAndTheAreas() {
        let end = here(200, 300)
        func risks(_ areas: [AvoidArea], _ police: [AvoidArea] = [], danger: Int = 0) -> WalkRisks {
            WalkRisks(dangerMetres: danger, placeInside: false, policeZone: nil).adding(line: corner, to: end, areas: areas + police)
        }
        XCTAssertEqual(risks([]), .none)
        XCTAssertEqual(risks([square(900, 900)], [square(900, 0, police: true)]), .none)
        XCTAssertEqual(risks([], danger: 40).dangerMetres, 40)
        XCTAssertTrue(risks([square(200, 300)]).placeInside)
        // Police data counts for the place too, and the line says which zone. One it only goes around is no warning.
        let there = risks([], [square(900, 0, police: true), square(200, 300, police: true)])
        XCTAssertTrue(there.placeInside)
        XCTAssertEqual(there.policeZone, "Passes a red zone from police data (Elm Street).")
        XCTAssertEqual(there.warnings("Davenport").count, 2)
        // The same sentence as the walk's own line, so the two can't disagree.
        let onTheWay = [square(100, 0, police: true)]
        XCTAssertEqual(risks([], onTheWay).policeZone, Hotspots.zoneLine(safe: route(), fastest: route(), zones: onTheWay))
    }

    func testALineThatOnlyClipsAnAreaWarnsAndClaimsNothing() {
        let end = here(200, 300), touches = ["This route touches an area to avoid."]
        func risks(_ areas: [AvoidArea], danger: Int = 0) -> WalkRisks {
            WalkRisks(dangerMetres: danger, placeInside: false, policeZone: nil).adding(line: corner, to: end, areas: areas)
        }
        // On a street away from its middle (nothing counted), at the start, and a corner between two 15 m points.
        for area in [square(200, 40), square(0, 0), square(100, 19.9)] {
            let r = risks([area])
            XCTAssertEqual(r.dangerMetres, 0)
            XCTAssertEqual(r.warnings("Davenport"), touches)
            let fast = WalkRouter.Route(path: corner, metres: 400, minutes: 5, dangerMetres: 200, steps: [], quiet: .init())
            let way = Destination.wayDetails(route(), fastest: fast, risks: r, quietNote: "")
            XCTAssertFalse(way.contains(Destination.goesAround))
        }
        // Only the straight piece from where she is to the first street crosses it: the whole blue line counts.
        let gap = square(-50, 0), joined = [at(-150, 0)] + corner
        XCTAssertEqual(risks([gap]), .none)
        XCTAssertEqual(WalkRisks.none.adding(line: joined, to: end, areas: [gap]).warnings("X"), touches)
        XCTAssertEqual(WalkRisks.none.adding(line: joined, to: end, areas: [square(-50, 0, police: true)]).warnings("X"),
                       ["Passes a red zone from police data (Elm Street)."])
        // One line for one thing: already counted, or the area the place itself is in. Another area is said too.
        XCTAssertEqual(risks([square(200, 40)], danger: 40).warnings("X").count, 1)
        XCTAssertEqual(risks([square(200, 300)]).warnings("X").count, 1)
        XCTAssertEqual(risks([square(200, 300), square(200, 40)]).warnings("X").count, 2)
    }

    func testAreasThatLoadLaterAddWarningsAndNeverTakeOneAway() {
        let end = here(200, 300), known = walk()
        let later = known.risks.adding(line: known.path, to: end, areas: [square(100, 0), square(200, 100, police: true), square(200, 300)])
        XCTAssertEqual(later.warnings("X").count, 3)
        XCTAssertEqual(later.adding(line: known.path, to: end, areas: []), later, "areas that are gone again")
        XCTAssertEqual(known.key, walk().key, "the late clock goes by the key, which has no risks in it")
        // What the description said before it was known is gone, and the rest stays.
        func lines(_ risks: WalkRisks) -> [String] {
            RouteDetails.lines(way: [Destination.quickWayDetails, Destination.goesAround, "On busy, lit streets."], avoidedAreas: 1,
                               zoneLine: "Goes around a red zone from police data.", quietNote: "Quiet.", note: "", dashed: false, risks: risks)
        }
        XCTAssertEqual(lines(.none).count, 6)
        XCTAssertEqual(lines(later), ["On busy, lit streets.", "Quiet."])
        XCTAssertEqual(RouteDetails.claims([Destination.quickWayDetails], allowed: false), [], "areas not loaded: nothing is claimed")
    }

    // MARK: routes Ask Beacon is still finding

    @MainActor func testLeavingAskOrNavigatingDropsARouteStillBeingFound() {
        let city = CityService(), asked = city.askRoutes
        city.dropAskRoutes()
        XCTAssertNotEqual(asked, city.askRoutes)
        XCTAssertNil(city.walk, "dropping never touches the walk")
    }

    // MARK: the card's description

    func testTheDescriptionHasOnlyCalmExtras() {
        func lines(way: [String] = [], avoided: Int = 0, zone: String = "", quiet: String = "", note: String = "", dashed: Bool = false) -> [String] {
            RouteDetails.lines(way: way, avoidedAreas: avoided, zoneLine: zone, quietNote: quiet, note: note, dashed: dashed, risks: .none)
        }
        XCTAssertEqual(lines(), [])
        XCTAssertEqual(lines(zone: "Passes a red zone from police data (Elm Street)."), [], "a warning: on the card itself")
        XCTAssertEqual(lines(way: ["On busy, lit streets."], avoided: 2, zone: "Goes around a red zone from police data.", quiet: "Quiet.", note: "Elm 200 m.", dashed: true),
                       ["On busy, lit streets.", "Goes around 2 areas to avoid at night.", "Goes around a red zone from police data.", "Quiet.", "Elm 200 m.", "Grey dashes: the shortest way."])
        XCTAssertEqual(lines(avoided: 1), ["Goes around an area to avoid at night."])
    }

    func testTheDescriptionNeverClaimsMoreThanTheWarnings() {
        func way(_ minutes: Int, danger: Int = 0) -> WalkRouter.Route { .init(path: corner, metres: 500, minutes: minutes, dangerMetres: danger, steps: [], quiet: .init()) }
        func details(_ r: WalkRouter.Route, _ f: WalkRouter.Route?, inside: Bool = false, police: String? = nil, quiet: String = "") -> [String] {
            Destination.wayDetails(r, fastest: f, risks: .init(dangerMetres: r.dangerMetres, placeInside: inside, policeZone: police), quietNote: quiet)
        }
        let lit = "On busy, lit streets.", longer = "3 min longer than the fastest way, and it stays on busier streets.", around = "It goes around the areas to avoid."
        XCTAssertEqual(details(way(6), way(6)), [lit])
        XCTAssertEqual(details(way(9), way(6, danger: 200)), [lit, longer, around])
        // "Goes around the areas" only when nothing on the card says otherwise.
        XCTAssertEqual(details(way(9), way(6, danger: 200), inside: true), [lit, longer])
        XCTAssertEqual(details(way(9), way(6, danger: 200), police: "Passes a red zone from police data."), [lit, longer])
        XCTAssertEqual(details(way(9, danger: 150), way(6, danger: 200)), [], "through an area: nothing calm about the way")
        XCTAssertEqual(details(way(6), nil, quiet: "Part of this route is unlit footpath, quiet after dark."), [], "not lit and unlit")
        // The website's words, so the two don't drift apart.
        XCTAssertEqual(Destination.wayText(way(9), fastest: way(6, danger: 200)), "500 m · 9 min on busy, lit streets. \(longer) \(around)")
        XCTAssertTrue(Destination.wayText(way(9, danger: 150), fastest: nil).hasSuffix(Destination.dangerAdvice))
        XCTAssertTrue(Destination.quickWayText(metres: 500).hasSuffix(Destination.quickWayDetails))
    }

    // MARK: which walk it is

    func testANoteKeepsTheWalkAndAnotherRouteOrPlaceIsNew() {
        XCTAssertEqual(walk().key, walk(note: "Take Elm Street.").key)
        XCTAssertNotEqual(walk().key, walk(metres: 510).key)
        XCTAssertNotEqual(walk().key, walk(name: "Yale Law School").key)
        XCTAssertEqual(walk().key, "Davenport College|41.31|-72.93|500", "what the late alert has always gone by")
    }

    func testArrivingStaysAndTheScreenTurnsOffByItself() {
        let place = here(200, 300), minute: Millis = 60_000
        var s = GuideSession(key: "k", to: place, minutes: 6, startedAt: 1000)
        s.onFix(nil); s.onFix(fix(place, time: 999)); s.onFix(fix(place, accuracy: 100)); s.onFix(fix(place, accuracy: nil)); s.onFix(fix(here(0, 0)))
        XCTAssertFalse(s.arrived)
        XCTAssertEqual(s.screenOnFor(now: 1000), 26 * minute)
        XCTAssertEqual(s.screenOnFor(now: 1000 + 25 * minute), minute)
        XCTAssertEqual(s.screenOnFor(now: 1000 + 60 * minute), 0)
        s.onFix(fix(place)); s.onFix(fix(here(0, 0)))
        XCTAssertTrue(s.arrived, "only a tap closes it")
        XCTAssertEqual(s.screenOnFor(now: 1000), 0)
    }

    // MARK: where she is on the line

    func testHowFarIsLeft() throws {
        func spot(_ north: Double, _ east: Double) throws -> WalkGuide.Spot { try XCTUnwrap(WalkGuide.spot(on: corner, at: here(north, east))) }
        XCTAssertEqual(try spot(0, 0).left, 500, accuracy: 1)
        XCTAssertEqual(try spot(100, 10).left, 400, accuracy: 1)      // between two corners, beside the line
        XCTAssertEqual(try spot(100, 10).off, 10, accuracy: 0.5)
        XCTAssertEqual(try spot(200, 100).left, 200, accuracy: 1)
        XCTAssertEqual(try spot(200, 300).left, 0, accuracy: 1)
        XCTAssertEqual(try spot(100, -80).off, 80, accuracy: 0.5)
        // Which way the line goes: north, east around the corner, and nothing to say at its end.
        XCTAssertEqual(try XCTUnwrap(try spot(50, 0).ahead), 0, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(try spot(185, 0).ahead), 45, accuracy: 2)
        XCTAssertEqual(try XCTUnwrap(try spot(200, 50).ahead), 90, accuracy: 1)
        XCTAssertNil(try spot(200, 300).ahead)
    }

    func testAWayThereAndBackNeverSaysTooLittle() throws {
        let path = [at(0, 0), at(300, 0), at(0, 0), at(0, 100)]
        XCTAssertEqual(try XCTUnwrap(WalkGuide.spot(on: path, at: here(100, 0))).left, 600, accuracy: 1)
    }

    func testOddLines() {
        XCTAssertNil(WalkGuide.spot(on: [], at: here(0, 0)))
        XCTAssertEqual(WalkGuide.spot(on: [at(0, 0)], at: here(30, 0))?.left, 0)
        XCTAssertNil(WalkGuide.spot(on: [at(0, 0), at(0, 0)], at: here(0, 0))?.ahead)
        XCTAssertEqual(try XCTUnwrap(WalkGuide.spot(on: [at(0, 0), at(0, 0), at(100, 0)], at: here(0, 0))).left, 100, accuracy: 1)
    }

    // MARK: what the screen says

    private func status(_ fix: LocationFix?, now: Millis = 2000, denied: Bool = false, arrived: Bool = false) -> WalkGuide.Status {
        WalkGuide.status(fix: fix, path: corner, now: now, denied: denied, arrived: arrived)
    }

    func testDistanceOnlyFromAGoodNewReading() {
        XCTAssertEqual(status(fix(here(100, 0))), .going(metres: 400))
        XCTAssertEqual(status(fix(here(200, 299))), .going(metres: 10), "never 0 m before she has arrived")
        XCTAssertEqual(status(nil), .finding)
        XCTAssertEqual(status(fix(here(100, 0), accuracy: 61)), .finding)
        XCTAssertEqual(status(fix(here(100, 0), accuracy: nil)), .finding)
        XCTAssertEqual(status(fix(here(100, 0)), now: 61_001), .lost)
        XCTAssertEqual(status(fix(here(100, 0)), now: 61_000), .going(metres: 400))
        XCTAssertEqual(status(fix(here(100, 0)), denied: true), .locationOff)
        XCTAssertEqual(status(nil, denied: true, arrived: true), .arrived)
    }

    func testOffTheLineNeedsMoreThanAWeakReading() {
        XCTAssertEqual(status(fix(here(100, -49))), .going(metres: 400))
        XCTAssertEqual(status(fix(here(100, -55))), .offLine)
        XCTAssertEqual(status(fix(here(100, -55), accuracy: 30)), .going(metres: 400))
        XCTAssertEqual(status(fix(here(100, -70), accuracy: 30)), .offLine)
    }

    func testWords() {
        XCTAssertNil(WalkGuide.Status.going(metres: 650).message)
        XCTAssertEqual(WalkGuide.Status.going(metres: 650).left?.distance, "650 m"); XCTAssertEqual(WalkGuide.Status.going(metres: 650).left?.minutes, "8 min")
        for s in [WalkGuide.Status.offLine, .finding, .lost, .locationOff, .arrived] {
            XCTAssertNil(s.left, "no distance that could be wrong")
            let text = (s.message ?? "").lowercased()
            XCTAssertFalse(text.isEmpty)
            for wrong in ["safe", "go back", "turn left", "turn right"] { XCTAssertFalse(text.contains(wrong), text) }
        }
    }

    // MARK: where the map looks

    func testTheMapTurnsTheWaySheFacesOrElseTheWayTheLineGoes() throws {
        func shot(_ p: GeoPoint, facing: Double? = nil, last: WalkGuide.Shot? = nil, northUp: Bool = false) -> WalkGuide.Shot {
            WalkGuide.shot(at: p, facing: facing, path: corner, last: last, northUp: northUp)
        }
        XCTAssertEqual(shot(here(200, 50), facing: 250).heading, 250)
        XCTAssertEqual(shot(here(200, 50)).heading, 90, accuracy: 1)
        XCTAssertEqual(shot(here(200, 50), facing: 250, northUp: true).heading, 0)
        // Off the line: it looks from higher up, and never points along a line she isn't on.
        let off = shot(here(100, -200), last: .init(at: here(0, 0), heading: 33, distance: WalkGuide.close))
        XCTAssertEqual(off.heading, 33)
        XCTAssertEqual(off.distance, 1800, accuracy: 10)
        XCTAssertEqual(shot(here(100, -3000)).distance, WalkGuide.farthest)
        XCTAssertEqual(shot(here(100, 5)).distance, WalkGuide.close)
        XCTAssertEqual(WalkGuide.shot(at: here(0, 0), facing: nil, path: [], last: nil, northUp: false).heading, 0)
        // She stands a little below the middle of the view.
        let east = WalkGuide.Shot(at: here(0, 0), heading: 90, distance: 450)
        XCTAssertEqual(WalkGuide.middle(east, northUp: false).meters(to: here(0, 45)), 0, accuracy: 1)
        XCTAssertEqual(WalkGuide.middle(east, northUp: true), here(0, 0))
    }

    func testTheMapIgnoresSmallChanges() {
        let was = WalkGuide.Shot(at: here(0, 0), heading: 359, distance: 450)
        func moves(_ north: Double = 0, heading: Double = 359, distance: Double = 450) -> Bool {
            WalkGuide.shouldMove(from: was, to: .init(at: here(north, 0), heading: heading, distance: distance))
        }
        XCTAssertTrue(WalkGuide.shouldMove(from: nil, to: was))
        XCTAssertFalse(moves(2)); XCTAssertTrue(moves(3.5))
        XCTAssertFalse(moves(heading: 2), "3 degrees, across north"); XCTAssertTrue(moves(heading: 5))
        XCTAssertFalse(moves(distance: 500)); XCTAssertTrue(moves(distance: 600))
    }

    func testTurningTheShortWay() {
        XCTAssertEqual(Facing.turn(from: 359, to: 1), 2); XCTAssertEqual(Facing.turn(from: 1, to: 359), -2)
        XCTAssertEqual(Facing.turn(from: 10, to: 100), 90); XCTAssertEqual(Facing.turn(from: 725, to: 10), 5)
        XCTAssertEqual(Facing.turn(from: -350, to: 350), -20); XCTAssertEqual(abs(Facing.turn(from: 0, to: 180)), 180)
    }

    // Looking at how far is left never touches the walk, so the clock that alerts her people is the same one.
    func testNavigatingDoesNotRestartTheLateClock() {
        let w = walk(), place = w.to.point
        var watch = RouteWatch(id: w.key, name: w.to.name, to: place, minutes: w.minutes, startedAt: 0, from: here(900, 0))
        watch.onFix(here(800, 0), accuracyMeters: 5)
        let s = GuideSession(key: w.key, to: place, minutes: w.minutes, startedAt: 5 * 60_000)   // Navigate pressed 5 minutes later
        XCTAssertEqual(s.key, watch.id)
        XCTAssertFalse(watch.becameLate(now: 10 * 60_000))
        XCTAssertTrue(watch.becameLate(now: 11 * 60_000), "6 minutes and 5 to spare, from when the route showed")
    }
}
