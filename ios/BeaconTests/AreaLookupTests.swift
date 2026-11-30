import XCTest
@testable import Beacon

// Another city's areas to avoid (Ask Beacon, before booking a hotel there): which city a question names (the
// same cases as web/tests/arearesearch.test.js), small shapes made big enough to see, the 20 km rule, reading
// the map search's and the researchAreas function's answers, and the wording.
final class AreaLookupTests: XCTestCase {
    private let lisbon = GeoPoint(lat: 38.7077, lng: -9.1366)

    func testFindsTheCityInQuestionsAboutItsAreas() {
        XCTAssertEqual(AreaLookup.cityAsked("Show me the dangerous areas in Lisbon"), "Lisbon")
        XCTAssertEqual(AreaLookup.cityAsked("show dangerous areas in new haven on the map"), "new haven")
        XCTAssertEqual(AreaLookup.cityAsked("Is Naples safe?"), "Naples")
        XCTAssertEqual(AreaLookup.cityAsked("where not to stay in Rio de Janeiro"), "Rio de Janeiro")
        XCTAssertEqual(AreaLookup.cityAsked("Which neighbourhoods should I avoid in São Paulo at night?"), "São Paulo")
        XCTAssertEqual(AreaLookup.cityAsked("looking for a safe hotel in Tel Aviv"), "Tel Aviv")
    }

    func testNoCityWhenNoOtherPlaceIsNamed() {
        for q in ["Which areas should I avoid?", "I'm in a dangerous area", "Is it safe to walk here at night?", "I think I'm being followed", "Where can I get help?",
                  "Is a ticket seller in Battery Park legit?", "Way back to my hotel", "What's the emergency number?", "is this area safe", "I feel unsafe in the park", ""] {
            XCTAssertNil(AreaLookup.cityAsked(q), q)
        }
    }

    func testCityAskedDropsFillerWords() {
        XCTAssertEqual(AreaLookup.cityAsked("  Is downtown Miami dangerous?  "), "Miami")
        XCTAssertEqual(AreaLookup.cityAsked("Areas to avoid in downtown Los Angeles tonight"), "Los Angeles")
        XCTAssertEqual(AreaLookup.cityAsked("Where not to stay in Rome, please!"), nil) // a comma is not part of a name
        XCTAssertEqual(AreaLookup.cityAsked("where not to stay in Rome please"), "Rome")
    }

    func testAShapeUnder100MetresAcrossBecomesAnEightSidedArea() {
        // A street corner: four points a few metres apart.
        let corner = [[38.70770, -9.13660], [38.70772, -9.13660], [38.70772, -9.13657], [38.70770, -9.13657]]
        let shown = AreaLookup.seen(corner)
        XCTAssertEqual(shown.count, 8)
        let middle = GeoPoint(lat: 38.70771, lng: -9.136585)
        for p in shown { XCTAssertEqual(middle.meters(to: GeoPoint(lat: p[0], lng: p[1])), 120, accuracy: 2) }
        XCTAssertEqual(shown[0][0], 38.708796, accuracy: 1e-6) // the first corner is due north, to six decimals
        XCTAssertEqual(shown[0][1], -9.136585, accuracy: 1e-6)
    }

    func testABigShapeIsKeptAsItIs() {
        let block = [[38.7070, -9.1370], [38.7070, -9.1350], [38.7085, -9.1350], [38.7085, -9.1370]]
        XCTAssertEqual(AreaLookup.seen(block), block)
        XCTAssertEqual(AreaLookup.seen([]), [])
    }

    func testOnlyAreasWithin20KmOfTheCityAreKept() {
        let block = [[38.7070, -9.1370], [38.7070, -9.1350], [38.7085, -9.1350], [38.7085, -9.1370]]
        let far = block.map { [$0[0] + 0.5, $0[1]] } // about 55 km north: the map search put the name in another town
        let corner = [[38.7200, -9.1400], [38.72001, -9.1400], [38.72001, -9.13999]]
        let kept = AreaLookup.near([ResearchedArea(name: "Near", ring: block), ResearchedArea(name: "Far", ring: far), ResearchedArea(name: "Corner", ring: corner)], center: lisbon)
        XCTAssertEqual(kept.map(\.name), ["Near", "Corner"])
        XCTAssertEqual(kept[0].ring, block)
        XCTAssertEqual(kept[1].ring.count, 8) // drawn big enough to see
    }

    func testReadsTheFunctionsAnswer() throws {
        let json = """
        {"areas":[
          {"id":"a1","name":"Intendente","why":"Pickpockets reported at night.","fromHour":22,"toHour":5,
           "ring":[[38.7200,-9.1350],[38.7200,-9.1330],[38.7215,-9.1330]],
           "sources":[{"url":"https://en.wikivoyage.org/wiki/Lisbon","site":"Wikivoyage","quote":"…"},{"url":"javascript:alert(1)","site":"bad"}]},
          {"id":"a2","name":"No shape","ring":[[38.72,-9.13]]},
          {"id":"a3","ring":[[38.72,-9.13],[38.72,-9.14],[38.73,-9.14]]},
          {"id":"a4","name":"Bad point","ring":[[38.72,-9.13],[38.72],[38.73,-9.14],[38.73,-9.13]]},
          {"id":"a5","name":"Bare","ring":[[38.72,-9.13],[38.72,-9.14],[38.73,-9.14]]}
        ],"partial":false,"cached":true}
        """
        let areas = try XCTUnwrap(AreaLookup.areas(fromAnswer: try JSONSerialization.jsonObject(with: Data(json.utf8))))
        XCTAssertEqual(areas.map(\.name), ["Intendente", "Bare"])
        XCTAssertEqual(areas[0], ResearchedArea(name: "Intendente", why: "Pickpockets reported at night.", fromHour: 22, toHour: 5,
                                                ring: [[38.72, -9.135], [38.72, -9.133], [38.7215, -9.133]],
                                                sources: [.init(url: "https://en.wikivoyage.org/wiki/Lisbon", site: "Wikivoyage")]))
        XCTAssertEqual(areas[1], ResearchedArea(name: "Bare", ring: [[38.72, -9.13], [38.72, -9.14], [38.73, -9.14]]))
    }

    func testAnAnswerInAnotherShapeIsNotRead() {
        XCTAssertNil(AreaLookup.areas(fromAnswer: nil))
        XCTAssertNil(AreaLookup.areas(fromAnswer: ["error": "busy"]))
        XCTAssertNil(AreaLookup.areas(fromAnswer: ["areas": "none"]))
        XCTAssertEqual(AreaLookup.areas(fromAnswer: ["areas": [Any](), "partial": true]), [])
    }

    func testReadsTheMapSearchAndAcceptsOnlyPlacesPeopleLiveIn() {
        func hit(_ kind: String, address: String) -> Data {
            Data(#"[{"lat":"38.7077507","lon":"-9.1365919","name":"Lisboa","type":"administrative","addresstype":"\#(kind)","address":{\#(address)}}]"#.utf8)
        }
        XCTAssertEqual(AreaLookup.city(fromSearch: hit("city", address: #""city":"Lisbon","country":"Portugal""#)),
                       FoundCity(name: "Lisbon", country: "Portugal", at: GeoPoint(lat: 38.7077507, lng: -9.1365919)))
        XCTAssertEqual(AreaLookup.city(fromSearch: hit("village", address: #""village":"Óbidos","country":"Portugal""#))?.name, "Óbidos")
        XCTAssertEqual(AreaLookup.city(fromSearch: hit("suburb", address: #""suburb":"Alfama","country":"Portugal""#))?.name, "Lisboa") // the result's own name
        XCTAssertNil(AreaLookup.city(fromSearch: hit("city", address: #""city":"Lisbon""#)))                       // no country
        XCTAssertNil(AreaLookup.city(fromSearch: hit("road", address: #""road":"Rua Augusta","country":"Portugal""#))) // a street
        XCTAssertNil(AreaLookup.city(fromSearch: hit("country", address: #""country":"Portugal""#)))
        XCTAssertNil(AreaLookup.city(fromSearch: Data("[]".utf8)))
        XCTAssertNil(AreaLookup.city(fromSearch: Data("not json".utf8)))
        // With no "addresstype", the result's "type" decides.
        XCTAssertEqual(AreaLookup.city(fromSearch: Data(#"[{"lat":"40.85","lon":"14.27","name":"Napoli","type":"city","address":{"city":"Naples","country":"Italy"}}]"#.utf8))?.name, "Naples")
    }

    func testTheWordsAreTheWebsites() {
        let ring = [[38.7070, -9.1370], [38.7070, -9.1350], [38.7085, -9.1350]]
        func look(_ n: Int) -> CityLook { CityLook(name: "Lisbon", country: "Portugal", at: lisbon, areas: (0..<n).map { ResearchedArea(name: "Area \($0 + 1)", ring: ring) }) }
        XCTAssertEqual(AreaLookup.waiting("Lisbon"), "Looking up areas to avoid in Lisbon. The first time for a city, this can take a minute…")
        XCTAssertEqual(AreaLookup.answer(look(0)), "I found no areas to avoid named for Lisbon, Portugal in travel advice or reports. That doesn't mean everywhere there is safe: ask your hotel which streets to skip at night.")
        XCTAssertEqual(AreaLookup.answer(look(1)), "1 area to avoid at night in Lisbon, Portugal: Area 1. From travel advice and local reports; open the map to see where they are.")
        XCTAssertEqual(AreaLookup.answer(look(7)), "7 areas to avoid at night in Lisbon, Portugal: Area 1; Area 2; Area 3; Area 4; Area 5; Area 6; and more. From travel advice and local reports; open the map to see where they are.")
        XCTAssertEqual(AreaLookup.showLabel(look(1)), "Show Lisbon on the map")
        XCTAssertEqual(AreaLookup.cardTitle(look(0)), "Lisbon: no areas to avoid at night")
        XCTAssertEqual(AreaLookup.cardTitle(look(1)), "Lisbon: 1 area to avoid at night")
        XCTAssertEqual(AreaLookup.cardTitle(look(5)), "Lisbon: 5 areas to avoid at night")
        XCTAssertEqual(AreaLookup.cardNote(look(0)), "None named in travel advice or reports. That doesn't mean everywhere is safe.")
        XCTAssertEqual(AreaLookup.cardNote(look(2)), "Tap a red area to see why and where it comes from.")
    }

    func testATappedAreaSaysWhyAndWhereItComesFrom() {
        let ring = [[38.7070, -9.1370], [38.7070, -9.1350], [38.7085, -9.1350], [38.7085, -9.1370]]
        let area = ResearchedArea(name: "Intendente", why: "Pickpockets reported at night.", ring: ring,
                                  sources: [.init(url: "https://en.wikivoyage.org/wiki/Lisbon", site: "Wikivoyage"), .init(url: "https://www.gov.uk/x", site: ""), .init(url: "https://b", site: "Wikivoyage")])
        XCTAssertEqual(AreaLookup.detail(area), "Pickpockets reported at night.\n\nReported online: Wikivoyage, www.gov.uk")
        XCTAssertEqual(AreaLookup.detail(ResearchedArea(name: "Bare", ring: ring)), "")
        // A tap inside the shape picks it; a tap beside it picks it only when close enough for a finger.
        XCTAssertEqual(CityLookMap.area(at: GeoPoint(lat: 38.7078, lng: -9.1360), within: 0, in: [area])?.name, "Intendente")
        XCTAssertEqual(CityLookMap.area(at: GeoPoint(lat: 38.7069, lng: -9.1371), within: 50, in: [area])?.name, "Intendente")
        XCTAssertNil(CityLookMap.area(at: GeoPoint(lat: 38.7000, lng: -9.1371), within: 50, in: [area]))
    }
}
