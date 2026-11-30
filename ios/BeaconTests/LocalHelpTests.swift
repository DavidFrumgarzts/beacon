import XCTest
@testable import Beacon

// The emergency numbers, places and embassy for where she is. Outside Brazil nothing from the Rio pack may show.
// Same numbers as web/js/emergency.js (its cases are web/tests/emergency.test.js).
final class LocalHelpTests: XCTestCase {
    private let pack = PackStore.bundled()
    private let lapa = GeoPoint(lat: -22.9095, lng: -43.18421)
    private let chicago = GeoPoint(lat: 41.8827, lng: -87.6278)
    private let paris = GeoPoint(lat: 48.8566, lng: 2.3522)
    private let chicagoPolice = SafePlace(name: "1st District", kind: "police", lat: 41.883, lng: -87.63, open24h: true)
    private let chicagoHospital = SafePlace(name: "Northwestern Memorial", kind: "hospital", lat: 41.8947, lng: -87.6216, open24h: true)

    private func inChicago(fix: GeoPoint?) -> LocalHelp {
        LocalHelp.at(.init(fix: fix, city: "Chicago", country: "United States", countryCode: "us", cityAt: chicago, found: [chicagoHospital, chicagoPolice]), pack: pack)
    }

    private func sos(_ words: String, at point: GeoPoint, _ pack: SafetyPack) -> IncidentViewState {
        let fix = LocationFix(point: point, takenAtMillis: 1)
        let input = IncidentInput(sessionId: "s", method: .sosButton, userConfirmed: true, description: words, location: fix, startedAtMillis: 1)
        return IncidentViewStateMapper.map(IncidentReducer.reduce(IncidentState(), .startSos(input), now: 1).state, pack: pack, hour: 1, nowMillis: 1)
    }

    private func alertText(_ point: GeoPoint, _ pack: SafetyPack) -> String {
        IncidentMessages.alert(profile: UserProfile(name: "Noa"), sentence: "Noa needs help.", fix: LocationFix(point: point, takenAtMillis: 1), fixTime: nil, police: pack.police)
    }

    private func assertNothingFromRio(_ help: LocalHelp, at here: GeoPoint?, file: StaticString = #filePath, line: UInt = #line) {
        let prompt = AskBeaconPrompt.build(question: "q", pack: help.pack, here: here, hour: 1, numbersKnown: help.numbers.known)
        let answers = ["Where is the embassy?", "I need a hospital", "Where can I get help?", "Is this area OK now?", "What do I say?", "police number", "joke"]
            .map { AskBeaconRules.answer(question: $0, pack: help.pack, here: here, hour: 1) } + [AskBeaconPrompt.fallback(help.pack)]
        var rio = ["190", "192", pack.embassyName, pack.embassyPhone, "Rio de Janeiro", "Brazil"]
        rio += pack.safePlaces.map(\.name) + pack.zones.map(\.name) + pack.localPhrases.map(\.local)
        for text in answers + [prompt] {
            for word in rio { XCTAssertFalse(text.contains(word), "\(word) in: \(text)", file: file, line: line) }
        }
        XCTAssertEqual(help.pack.embassyPhone, "", file: file, line: line)
        XCTAssertFalse(help.inPackCity, file: file, line: line)
    }

    func testInRioNothingChanges() {
        // After the city was looked up, and from the first minute with no signal (GPS only).
        for place in [LocalHelp.Place(fix: lapa, city: "Rio de Janeiro", country: "Brazil", countryCode: "br", cityAt: lapa), LocalHelp.Place(fix: lapa)] {
            let help = LocalHelp.at(place, pack: pack)
            XCTAssertEqual(help.pack, pack)
            XCTAssertEqual(help.countryCode, "br")
            XCTAssertTrue(help.inPackCity && help.numbers.known)
            XCTAssertEqual(sos("Being followed", at: lapa, help.pack), sos("Being followed", at: lapa, pack))
            XCTAssertTrue(alertText(lapa, help.pack).contains("call 190 (police)"))
        }
        XCTAssertEqual(sos("I'm hurt", at: lapa, LocalHelp.at(.init(fix: lapa), pack: pack).pack).emergencyNumber, "192")
    }

    func testElsewhereInBrazilKeepsTheNumbersAndEmbassyButNoRioPlaces() {
        let saoPaulo = GeoPoint(lat: -23.5505, lng: -46.6333)
        let help = LocalHelp.at(.init(fix: saoPaulo, city: "São Paulo", country: "Brazil", countryCode: "br", cityAt: saoPaulo), pack: pack)
        XCTAssertEqual([help.pack.police, help.pack.ambulance], ["190", "192"])
        XCTAssertEqual(help.pack.embassyPhone, pack.embassyPhone)
        XCTAssertEqual(help.pack.safePlaces, [])
        XCTAssertEqual(help.pack.city, "São Paulo")
    }

    func testChicagoUses911AndChicagoPlacesEverywhere() {
        let help = inChicago(fix: chicago)
        XCTAssertEqual([help.pack.police, help.pack.ambulance], ["911", "911"])
        XCTAssertEqual(help.pack.safePlaces.map(\.name), ["1st District", "Northwestern Memorial"]) // nearest first
        XCTAssertEqual(help.pack.city, "Chicago")
        assertNothingFromRio(help, at: chicago)

        let view = sos("Being followed", at: chicago, help.pack)
        XCTAssertEqual(view.emergencyNumber, "911")
        XCTAssertEqual(view.suggestedPlace, SafePlacePicker.pick(here: chicago, places: help.pack.safePlaces, hour: 1)) // the same place as Home
        XCTAssertEqual(view.suggestedPlace?.place.name, "1st District")
        XCTAssertEqual(sos("I'm hurt", at: chicago, help.pack).emergencyNumber, "911")
        XCTAssertTrue(alertText(chicago, help.pack).contains("call 911 (police)"))

        XCTAssertEqual(AskBeaconRules.answer(question: "What's the police number?", pack: help.pack, here: chicago, hour: 1), "Police: 911. Ambulance: 911.")
        XCTAssertEqual(AskBeaconRules.answer(question: "Where is the embassy?", pack: help.pack, here: chicago, hour: 1), "I don't have an embassy number saved for here. Police: 911.")
    }

    func testA112Country() {
        let help = LocalHelp.at(.init(fix: paris, city: "Paris", country: "France", countryCode: "FR", cityAt: paris), pack: pack)
        XCTAssertEqual(help.numbers, EmergencyNumbers(police: "112", ambulance: "112", known: true))
        XCTAssertEqual(sos("Lost", at: paris, help.pack).emergencyNumber, "112")
        XCTAssertNil(sos("Lost", at: paris, help.pack).suggestedPlace) // none saved here: never Rio's
        XCTAssertTrue(alertText(paris, help.pack).contains("call 112 (police)"))
        assertNothingFromRio(help, at: paris)
    }

    func testUnlistedOrUnknownCountryIs112AndSaysItIsNotChecked() {
        let note = "112 works from most mobile phones; this country's own numbers aren't saved."
        for place in [LocalHelp.Place(fix: GeoPoint(lat: -25.28, lng: -57.63), city: "Asunción", country: "Paraguay", countryCode: "py", cityAt: GeoPoint(lat: -25.28, lng: -57.63)),
                      LocalHelp.Place(fix: chicago), LocalHelp.Place()] {
            let help = LocalHelp.at(place, pack: pack)
            XCTAssertEqual(help.numbers, EmergencyNumbers(police: "112", ambulance: "112", known: false))
            XCTAssertTrue(AskBeaconPrompt.build(question: "q", pack: help.pack, here: place.fix, hour: 1, numbersKnown: help.numbers.known).contains(note))
            assertNothingFromRio(help, at: place.fix)
        }
    }

    func testOfflineKeepsTheLastKnownCountry() {
        let noFix = inChicago(fix: nil)
        XCTAssertEqual(noFix.pack.police, "911")
        XCTAssertEqual(noFix.pack.safePlaces.map(\.name), ["1st District", "Northwestern Memorial"])
        assertNothingFromRio(noFix, at: nil)
        // 60 km from where the country was looked up, with no signal: still 911.
        XCTAssertEqual(inChicago(fix: GeoPoint(lat: 42.42, lng: -87.83)).pack.police, "911")
        // The phone was last in Chicago, but GPS says Lapa: Rio's numbers and places, before any lookup.
        let backInRio = inChicago(fix: lapa)
        XCTAssertEqual(backInRio.pack, pack)
    }

    func testLastKnownBrazilNeverShowsRiosEmbassyOrPlacesInAnotherCity() {
        // Landed in Chicago with no signal: the last known country's numbers (as on the web), but nothing else of Rio's.
        let help = LocalHelp.at(.init(fix: chicago, city: "Rio de Janeiro", country: "Brazil", countryCode: "br", cityAt: lapa, found: [chicagoPolice]), pack: pack)
        XCTAssertEqual(help.pack.police, "190")
        XCTAssertEqual(help.pack.embassyPhone, "")
        XCTAssertEqual(help.pack.embassyName, "")
        XCTAssertEqual(help.pack.localPhrases, [])
        XCTAssertEqual(help.pack.zones, [])
        XCTAssertEqual(help.pack.safePlaces.map(\.name), ["1st District"])
    }

    func testTheBookingsCountryCountsOnlyBeforeThePhonesIsKnown() {
        XCTAssertEqual(LocalHelp.at(.init(bookingCountry: "in"), pack: pack).pack.ambulance, "108")
        XCTAssertEqual(LocalHelp.at(.init(fix: chicago, countryCode: "us", cityAt: chicago, bookingCountry: "in"), pack: pack).pack.ambulance, "911")
        XCTAssertEqual(LocalHelp.at(.init(bookingCountry: "br"), pack: pack).pack.embassyPhone, "") // she may not be there yet
    }

    func testCountryNames() {
        XCTAssertEqual(LocalHelp.code(country: "Brazil"), "br")
        XCTAssertEqual(LocalHelp.code(country: "United States"), "us")
        XCTAssertEqual(LocalHelp.code(country: "Nowhere"), "")
    }
}
