import Foundation

// PURE LOGIC: the help that is right for where she is. The saved pack is for one city (Rio), so its numbers,
// embassy, places and areas must never be shown or dialed somewhere else. Home, the SOS and its texts,
// Ask Beacon and the family alerts all use the pack this returns, so they always agree.
struct LocalHelp: Equatable, Sendable {
    var pack: SafetyPack            // the saved pack, with everything that doesn't belong here taken out or replaced
    var numbers: EmergencyNumbers
    var countryCode: String         // where the phone is, or was last known to be; "" when never known
    var inPackCity: Bool            // she is in the city the saved pack is for

    // What is known about where she is. `fix` is GPS now; city, country, code and `cityAt` are the last ones
    // looked up (saved, so they still work with no signal); `found` is OpenStreetMap's places near her.
    struct Place: Sendable {
        var fix: GeoPoint? = nil
        var city = ""
        var country = ""
        var countryCode = ""
        var cityAt: GeoPoint? = nil
        var bookingCountry = ""
        var found: [SafePlace] = []
    }

    static func at(_ place: Place, pack: SafetyPack) -> LocalHelp {
        let packCode = code(country: pack.country)
        let nearPack = place.fix.map { isNear(pack, $0) } ?? false
        // The last known country, except when GPS puts her in the pack's city and that country is from somewhere
        // else (or was never looked up): then it's the pack's. So Rio has its own numbers from the first minute.
        var phone = place.countryCode
        if nearPack, !packCode.isEmpty, !isClose(place.fix, place.cityAt, within: CityPlaces.sameCityMeters) || phone.isEmpty { phone = packCode }
        let numbers = EmergencyNumbers.here(phone: phone, booking: place.bookingCountry)

        // The last known country is good enough for the numbers (as on the web), but the embassy and phrases
        // need more: not when GPS says she has since gone far from where that country was looked up.
        let sure = nearPack || place.fix == nil || isClose(place.fix, place.cityAt, within: CityPlaces.far)
        let inPackCountry = sure && !packCode.isEmpty && phone.lowercased() == packCode

        let around = place.fix ?? place.cityAt
        let inPackCity = around.map { isNear(pack, $0) } ?? inPackCountry

        var out = pack
        out.police = numbers.police
        out.ambulance = numbers.ambulance
        if !inPackCountry { out.embassyName = ""; out.embassyPhone = ""; out.localPhrases = [] }
        if let around {
            out.safePlaces = CityPlaces.helpNear(pack: pack.safePlaces, found: place.found, at: around)
            if !inPackCity { out.safePlaces.sort { around.meters(to: $0.point) < around.meters(to: $1.point) } }
        } else if !inPackCountry {
            out.safePlaces = []
        }
        if !inPackCity {
            out.zones = []
            out.city = place.city
            out.country = place.country
        }
        return LocalHelp(pack: out, numbers: numbers, countryCode: phone, inPackCity: inPackCity)
    }

    // "Brazil" -> "br", from the phone's own list of countries; "" when the name isn't in it.
    static func code(country: String) -> String { codes[country.lowercased()] ?? "" }
    private static let codes: [String: String] = {
        let english = Locale(identifier: "en_US")
        return Locale.Region.isoRegions.reduce(into: [:]) { all, region in
            guard region.identifier.count == 2, let name = english.localizedString(forRegionCode: region.identifier) else { return }
            all[name.lowercased()] = region.identifier.lowercased()
        }
    }()

    private static func isNear(_ pack: SafetyPack, _ p: GeoPoint) -> Bool {
        pack.safePlaces.contains { p.meters(to: $0.point) < CityPlaces.far } || pack.zones.contains { ZoneChecker.distanceToZone(p, $0) < CityPlaces.far }
    }

    private static func isClose(_ a: GeoPoint?, _ b: GeoPoint?, within metres: Double) -> Bool {
        guard let a, let b else { return false }
        return a.meters(to: b) < metres
    }
}
