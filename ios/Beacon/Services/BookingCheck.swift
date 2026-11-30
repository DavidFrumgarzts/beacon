import CoreLocation
import Foundation
import MapKit

// A checked booking, as saved on the phone (UserDefaults "beacon.booking", the same key and fields as the web).
// It is also her trip: where she's staying, when, and in which country (for the emergency numbers).
struct BookingCheck: Codable, Equatable, Sendable {
    var booking: BookingFields
    var at: [Double]              // the hotel, [lat, lng]
    var countryCode: String       // two letters, lower case ("" when the map didn't say)
    var hospitalCount: Int?       // within 60 km; nil when the search failed
    var nearest: NearestHospital?
    var warning: HospitalWarning
    var aiSource: String?         // "on_device", "in_cloud", nil = plain reading
    var sample: Bool
    var savedAt: Double
    var exact: Bool? = nil        // the map found its street address, not just its town
    var typed: Bool? = nil        // an address she typed herself ("Where are you staying?"), not a booking

    var hotelPoint: GeoPoint { GeoPoint(lat: at[0], lng: at[1]) }
    var ranOnDevice: Bool? { aiSource.map { $0 == "on_device" } }
}

enum BookingError: Error, Equatable {
    case noAi, unreadable, notFound

    var text: String {
        switch self {
        case .noAi: "Beacon couldn't read that booking. Check the hotel name and address are in the text."
        case .unreadable: "Beacon couldn't find a hotel and town in that text."
        case .notFound: "Beacon couldn't find that hotel on the map."
        }
    }
}

// The saved booking (her trip). The sample is never saved.
enum BookingStore {
    static let key = "beacon.booking"

    static var saved: BookingCheck? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(BookingCheck.self, from: $0) }
    }

    static func save(_ check: BookingCheck) {
        if let data = try? JSONEncoder().encode(check) { UserDefaults.standard.set(data, forKey: key) }
    }

    // There is one saved hotel, CityService.hotel (Safe walk goes back to it). A booking sets it, but only when
    // its street was found: a pin in the middle of the town is not a place to walk back to at night.
    static func hotel(for check: BookingCheck) -> CityService.Place? {
        guard !check.sample, check.exact == true else { return nil }
        return CityService.Place(name: check.booking.hotel, lat: check.at[0], lng: check.at[1], detail: "Your hotel")
    }

    // She picked her hotel on the map herself. A booking found only by its town gets that exact place; a booking
    // for another place is no longer her hotel (nil).
    static func afterPicking(_ place: CityService.Place, _ check: BookingCheck) -> BookingCheck? {
        if check.hotelPoint.meters(to: place.point) < 50 { return check }
        guard check.exact != true, check.hotelPoint.meters(to: place.point) < 30_000 else { return nil }
        var moved = check
        moved.at = [place.lat, place.lng]
        moved.exact = true
        return moved
    }

    static func hotelPicked(_ place: CityService.Place) {
        guard let check = saved else { return }
        if let next = afterPicking(place, check) { save(next) } else { UserDefaults.standard.removeObject(forKey: key) }
    }
}

// Booking text (pasted, or the sample), or an address she typed -> the hotel on the map, hospitals around it, the drive to the
// nearest one, and the 30-minute warning. The iOS twin of web/live/js/bookingflow.js and drive.js, with Apple's
// free MapKit search and directions instead of OpenStreetMap's servers.
@MainActor
enum BookingFlow {
    // Stages for the "Checking your booking" list: 0 reading, 1 map, 2 hospitals, 3 drive.
    static func check(_ text: String, onStage: (Int, String?) -> Void = { _, _ in }) async -> Result<BookingCheck, BookingError> {
        onStage(0, nil)
        let sample = text == Booking.sample
        let feature = sample ? AiFeatures.bookingSample : AiFeatures.booking
        let ai = await AiModels.readBooking(Booking.prompt(text), mode: feature.mode)
        if let ai { AiLog.record(feature: feature.key, source: ai.ranOnDevice ? "on_device" : "in_cloud", mode: feature.mode.rawValue) }
        guard let booking = ai.flatMap({ Booking.checked($0.fields) }) ?? Booking.readPlain(text) else {
            return .failure(ai == nil ? .noAi : .unreadable)
        }
        onStage(1, booking.hotel)
        var found = await geocode(booking.place)
        if found == nil { found = await geocode(booking.cityLine).map { var town = $0; town.exact = false; return town } }
        guard let place = found else { return .failure(.notFound) }
        return .success(await finish(booking, place, aiSource: ai.map { $0.ranOnDevice ? "on_device" : "in_cloud" }, sample: sample, typed: false, onStage: onStage))
    }

    // "Type my address" (setup's "Where are you staying?"): the same check for an address she types herself, her
    // home or her hotel. No AI reads anything: the address goes straight to the map search (web: checkAddress).
    static func checkAddress(_ address: String, onStage: (Int, String?) -> Void = { _, _ in }) async -> Result<BookingCheck, BookingError> {
        onStage(1, nil)
        guard let place = await geocode(StayPage.cleaned(address)) else { return .failure(.notFound) }
        return .success(await finish(StayPage.fields(address, city: place.city, country: place.country), place, aiSource: nil, sample: false, typed: true, onStage: onStage))
    }

    // The same check for one of Apple's suggestions: Apple already knows exactly which place it is. If Apple
    // can't open it, its text is looked up like a typed address.
    static func checkPicked(_ completion: MKLocalSearchCompletion, label: String, onStage: (Int, String?) -> Void = { _, _ in }) async -> Result<BookingCheck, BookingError> {
        onStage(1, nil)
        guard let item = try? await MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start().mapItems.first else {
            return await checkAddress(label, onStage: onStage)
        }
        let mark = item.placemark
        let place = Found(at: mark.coordinate, countryCode: (mark.isoCountryCode ?? "").lowercased(), exact: mark.thoroughfare != nil || item.pointOfInterestCategory != nil,
                          city: mark.locality ?? "", country: mark.country ?? "")
        return .success(await finish(StayPage.fields(label, city: place.city, country: place.country), place, aiSource: nil, sample: false, typed: true, onStage: onStage))
    }

    // The rest of a check once the place is on the map: hospitals around it, the drive to the nearest one, the
    // warning. Then it is saved as her trip and as the one saved hotel (the sample never is).
    private static func finish(_ booking: BookingFields, _ place: Found, aiSource: String?, sample: Bool, typed: Bool, onStage: (Int, String?) -> Void) async -> BookingCheck {
        onStage(2, nil)
        let hospitals = await hospitalsAround(place.at)
        onStage(3, nil)
        let drive = await nearestByCar(from: place.at, hospitals: hospitals ?? [])
        let warning = Booking.hospitalWarning(nearest: drive.map { ($0.name, $0.minutes) }, failed: hospitals == nil, found: hospitals?.count ?? 0)
        let result = BookingCheck(booking: booking, at: [place.at.latitude, place.at.longitude], countryCode: place.countryCode, hospitalCount: hospitals?.count,
                                  nearest: drive, warning: warning, aiSource: aiSource, sample: sample,
                                  savedAt: Date().timeIntervalSince1970 * 1000, exact: place.exact, typed: typed ? true : nil)
        if !sample {
            BookingStore.save(result)
            AppServices.shared.city.hotel = BookingStore.hotel(for: result)
        }
        return result
    }

    // Where it is, its two-letter country, whether a street or a named place was found (not just the town), and
    // the town and country the map named.
    private struct Found { var at: CLLocationCoordinate2D; var countryCode: String; var exact: Bool; var city: String; var country: String }

    private static func geocode(_ query: String) async -> Found? {
        guard !query.isEmpty, let mark = try? await CLGeocoder().geocodeAddressString(query).first, let loc = mark.location else { return nil }
        return Found(at: loc.coordinate, countryCode: (mark.isoCountryCode ?? "").lowercased(), exact: mark.thoroughfare != nil || !(mark.areasOfInterest ?? []).isEmpty,
                     city: mark.locality ?? "", country: mark.country ?? "")
    }

    private struct Hospital { var name: String; var at: CLLocationCoordinate2D; var airM: Double }

    // Hospitals within 60 km, nearest first by air. [] when there are none; nil when the search failed.
    // Apple gives at most 25, not always the nearest, so in a big city one search of 60 km can miss the closest
    // hospital: the 5 km around the hotel are searched too.
    private static func hospitalsAround(_ at: CLLocationCoordinate2D) async -> [Hospital]? {
        let close = await searchHospitals(at, radiusM: 5_000)
        guard let wide = await searchHospitals(at, radiusM: 60_000) else { return close?.isEmpty == false ? close : nil }
        return (wide + (close ?? [])).reduce(into: [Hospital]()) { kept, h in
            if !kept.contains(where: { $0.name == h.name && abs($0.airM - h.airM) < 1 }) { kept.append(h) }
        }
        .sorted { $0.airM < $1.airM }
    }

    private static func searchHospitals(_ at: CLLocationCoordinate2D, radiusM: Double) async -> [Hospital]? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "hospital"
        request.resultTypes = .pointOfInterest
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.hospital])
        request.region = MKCoordinateRegion(center: at, latitudinalMeters: radiusM * 2, longitudinalMeters: radiusM * 2)
        let here = GeoPoint(lat: at.latitude, lng: at.longitude)
        do {
            let items = try await MKLocalSearch(request: request).start().mapItems
            return items.compactMap { item -> Hospital? in
                let c = item.placemark.coordinate
                guard let name = item.name, !name.isEmpty else { return nil }
                return Hospital(name: name, at: c, airM: here.meters(to: GeoPoint(lat: c.latitude, lng: c.longitude)))
            }
            .filter { $0.airM <= radiusM }
            .sorted { $0.airM < $1.airM }
        } catch let error as MKError where error.code == .placemarkNotFound {
            return []   // the search worked and found nothing
        } catch {
            return nil
        }
    }

    // Drives to the 3 nearest hospitals by air; keeps the quickest. nil when none can be reached.
    private static func nearestByCar(from: CLLocationCoordinate2D, hospitals: [Hospital]) async -> NearestHospital? {
        var best: NearestHospital?
        for h in hospitals.prefix(3) {
            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
            request.destination = MKMapItem(placemark: MKPlacemark(coordinate: h.at))
            request.transportType = .automobile
            guard let eta = try? await MKDirections(request: request).calculateETA() else { continue }
            let minutes = Int((eta.expectedTravelTime / 60).rounded())
            if best == nil || minutes < best!.minutes {
                best = NearestHospital(name: h.name, at: [h.at.latitude, h.at.longitude], minutes: minutes, km: (eta.distance / 100).rounded() / 10)
            }
        }
        return best
    }

    // Turn-by-turn driving in Apple Maps, from the hotel to the hospital.
    static func mapsLink(from: [Double], to: [Double]) -> URL? {
        URL(string: Fixed.format("https://maps.apple.com/?saddr=%.5f,%.5f&daddr=%.5f,%.5f&dirflg=d", from[0], from[1], to[0], to[1]))
    }
}
