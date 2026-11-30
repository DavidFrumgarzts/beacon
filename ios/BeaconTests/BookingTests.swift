import XCTest
@testable import Beacon

// "Check your hotel": the same cases as web/tests for js/booking.js and js/emergency.js.
final class BookingTests: XCTestCase {
    func testThePlainReadingFindsTheSampleHotel() throws {
        let b = try XCTUnwrap(Booking.readPlain(Booking.sample))
        XCTAssertEqual(b.hotel, "Thar Stars Desert Camp (sample)")
        XCTAssertEqual(b.city, "Jaisalmer")
        XCTAssertEqual(b.country, "India")
        XCTAssertEqual(b.address, "Sam Sand Dunes Road, Sam, Jaisalmer, Rajasthan 345001, India")
        XCTAssertEqual(b.checkIn, "Thu 3 Dec 2026, 2:00 PM")
        XCTAssertEqual(b.checkOut, "Mon 7 Dec 2026, 11:00 AM")
    }

    func testThePlainReadingSkipsEmailHeaders() throws {
        let mail = """
        From: Bookings <stay@example.com>
        Subject: Your reservation is confirmed
        Your stay at Casa Lapa Guesthouse
        Rua Joaquim Silva 41, Lapa, Rio de Janeiro, Brazil
        Check-in: 12 Dec 2026
        """
        let b = try XCTUnwrap(Booking.readPlain(mail))
        XCTAssertEqual(b.hotel, "Casa Lapa Guesthouse")
        XCTAssertEqual(b.city, "Rio de Janeiro")
        XCTAssertEqual(b.country, "Brazil")
        XCTAssertEqual(b.checkIn, "12 Dec 2026")
        XCTAssertNil(Booking.readPlain("Thanks for your message, see you soon"))
    }

    func testTheAiAnswerNeedsAHotelAndACity() {
        let answer = #"Sure: {"hotel": " Casa Lapa ", "address": "Rua X 1", "city": "Rio de Janeiro", "country": "Brazil", "checkIn": "2026-12-12", "checkOut": ""}"#
        XCTAssertEqual(Booking.read(answer)?.hotel, "Casa Lapa")
        XCTAssertEqual(Booking.read(answer)?.checkIn, "2026-12-12")
        XCTAssertNil(Booking.read(#"{"hotel": "Casa Lapa", "city": ""}"#))
        XCTAssertNil(Booking.read("no json here"))
        XCTAssertTrue(Booking.prompt("x").contains("Reply with JSON only"))
    }

    func testHospitalWarningWords() {
        XCTAssertEqual(Booking.hospitalWarning(nearest: ("AIIMS Jodhpur", 220)).text, "No hospital within a 30-min drive. Nearest: AIIMS Jodhpur, 3 h 40 by car.")
        XCTAssertTrue(Booking.hospitalWarning(nearest: ("AIIMS Jodhpur", 220)).warn)
        XCTAssertEqual(Booking.hospitalWarning(nearest: ("Souza Aguiar", 6)), HospitalWarning(warn: false, text: "Nearest hospital: Souza Aguiar, 6 min by car."))
        XCTAssertTrue(Booking.hospitalWarning(nearest: nil, failed: true).unknown)
        XCTAssertEqual(Booking.hospitalWarning(nearest: nil, found: 4).text, "4 hospitals within 60 km. Drive times couldn't be checked right now.")
        XCTAssertEqual(Booking.hospitalWarning(nearest: nil).text, "No hospital found within 60 km. Save the ambulance number and plan how you'd get help.")
        XCTAssertEqual(Booking.time(60), "1 h"); XCTAssertEqual(Booking.time(65), "1 h 5"); XCTAssertEqual(Booking.time(30), "30 min")
    }

    func testNumbersFollowWhereSheIs() {
        XCTAssertEqual(EmergencyNumbers.forCountry("BR"), EmergencyNumbers(police: "190", ambulance: "192", known: true))
        XCTAssertEqual(EmergencyNumbers.forCountry("in").ambulance, "108")
        XCTAssertEqual(EmergencyNumbers.forCountry("fr").police, "112")
        XCTAssertFalse(EmergencyNumbers.forCountry("zz").known)
        XCTAssertEqual(EmergencyNumbers.here(phone: "us", booking: "in").police, "911")   // the phone wins
        XCTAssertEqual(EmergencyNumbers.here(phone: "", booking: "in").ambulance, "108")  // then the booking
        XCTAssertEqual(EmergencyNumbers.here().police, "112")
    }

    func testHotelAreaCheck() {
        let pack = PackStore.bundled()
        let zone = pack.zones.first { $0.level == .avoid }!
        let lats = zone.polygon.map { $0[0] }, lngs = zone.polygon.map { $0[1] }
        let middle = GeoPoint(lat: lats.reduce(0, +) / Double(lats.count), lng: lngs.reduce(0, +) / Double(lngs.count))
        if case .inside(let z) = HotelArea.check(middle, pack: pack) { XCTAssertEqual(z.name, zone.name) } else { XCTFail("the middle of an Avoid zone is inside it") }
        XCTAssertEqual(HotelArea.check(GeoPoint(lat: -22.97, lng: -43.18), pack: pack), .outside(city: pack.city))  // Copacabana: near, not inside
        XCTAssertEqual(HotelArea.check(GeoPoint(lat: 26.84, lng: 70.53), pack: pack), .noAreas)                   // Sam, Jaisalmer
        XCTAssertTrue(HotelArea.words(.noAreas, hotelCity: "Jaisalmer").title.contains("Jaisalmer"))
    }

    func testHotelAreaAlsoUsesTheAreasResearchedForTheCity() {
        let pack = PackStore.bundled()
        let ring = [[41.88, -87.64], [41.88, -87.63], [41.89, -87.63], [41.89, -87.64]]
        let area = AvoidArea(id: "a", name: "Test blocks", why: "Robberies reported.", origin: AvoidArea.reportedOnline, rings: [ring])
        let police = AvoidArea(id: "p", name: "Busy", why: "", origin: AvoidArea.policeData, rings: [ring])
        let inside = GeoPoint(lat: 41.885, lng: -87.635), near = GeoPoint(lat: 41.90, lng: -87.62)
        guard case .inside(let zone) = HotelArea.check(inside, pack: pack, researched: [area], city: "Chicago") else { return XCTFail("inside a researched area") }
        XCTAssertEqual(zone.name, "Test blocks")
        XCTAssertEqual(HotelArea.words(.inside(zone), hotelCity: "Chicago").detail, "Test blocks. Robberies reported. Come back by taxi to the door.")
        XCTAssertEqual(HotelArea.check(near, pack: pack, researched: [area], city: "Chicago"), .outside(city: "Chicago")) // never "for Rio"
        XCTAssertEqual(HotelArea.check(inside, pack: pack, researched: [police], city: "Chicago"), .noAreas)
        XCTAssertEqual(HotelArea.check(GeoPoint(lat: -22.97, lng: -43.18), pack: pack, researched: [area], city: "Chicago"), .outside(city: pack.city))
    }

    private func booking(exact: Bool?, sample: Bool = false) -> BookingCheck {
        BookingCheck(booking: BookingFields(hotel: "Hotel", address: "", city: "Chicago", country: "", checkIn: "", checkOut: ""), at: [41.8960, -87.6220],
                     countryCode: "us", hospitalCount: 1, nearest: nil, warning: HospitalWarning(warn: false, text: ""), aiSource: nil, sample: sample, savedAt: 1, exact: exact)
    }

    // One saved hotel: the booking's is the one Safe walk goes back to, so a stop on the way can still alert family.
    func testTheBookingsHotelIsTheOneSafeWalkUses() throws {
        let hotel = try XCTUnwrap(BookingStore.hotel(for: booking(exact: true)))
        XCTAssertNotNil(CityService.wayBack(from: GeoPoint(lat: 41.8827, lng: -87.6278), to: hotel, hotel: hotel, now: 1))
        XCTAssertNil(BookingStore.hotel(for: booking(exact: false)))                // only the town was found
        XCTAssertNil(BookingStore.hotel(for: booking(exact: true, sample: true)))   // the sample is never saved
    }

    func testPickingAHotelNeverLeavesASecondOne() {
        let same = CityService.Place(name: "Hotel", lat: 41.8960, lng: -87.6220)
        let other = CityService.Place(name: "Other", lat: 41.8796, lng: -87.6237)
        let rio = CityService.Place(name: "Rio", lat: -22.9095, lng: -43.18421)
        XCTAssertEqual(BookingStore.afterPicking(same, booking(exact: true)), booking(exact: true))
        XCTAssertNil(BookingStore.afterPicking(other, booking(exact: true)))
        XCTAssertEqual(BookingStore.afterPicking(other, booking(exact: false))?.at, [other.lat, other.lng])
        XCTAssertNil(BookingStore.afterPicking(rio, booking(exact: false)))
    }

    func testTheMapSearchNeverSaysTheCityTwice() {
        var b = BookingFields(hotel: "H", address: "163 E Walton Street, Chicago, United States", city: "Chicago", country: "United States", checkIn: "", checkOut: "")
        XCTAssertEqual(b.place, "163 E Walton Street, Chicago, United States")
        b.address = "163 E Walton Street"
        XCTAssertEqual(b.place, "163 E Walton Street, Chicago, United States")
        b.address = ""
        XCTAssertEqual(b.place, "Chicago, United States")
    }

    func testHospitalCountSaysWhenThereMayBeMore() {
        XCTAssertEqual(Booking.hospitalCount(13), "13 hospitals within 60 km")
        XCTAssertEqual(Booking.hospitalCount(1), "1 hospital within 60 km")
        XCTAssertEqual(Booking.hospitalCount(25), "25+ hospitals within 60 km")
        XCTAssertEqual(Booking.hospitalCount(nil), "Hospitals not checked yet")
    }

    func testARealBookingIsNeverReadInTheCloud() {
        XCTAssertEqual(AiFeatures.booking.mode, .onlyOnDevice)
        XCTAssertEqual(AiFeatures.bookingSample.mode, .preferOnDevice) // made-up text
    }
}
