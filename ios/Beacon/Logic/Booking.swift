import Foundation

// PURE LOGIC for "Check your hotel": the AI prompt, reading its answer, a plain reading without AI, and the
// hospital warning. The same rules and words as web/js/booking.js. The map lookups are in Services/BookingCheck.swift.

// What Beacon reads from a booking. Same fields as BOOKING_SCHEMA on the web; "" when the booking doesn't say.
struct BookingFields: Codable, Equatable, Sendable {
    var hotel: String
    var address: String
    var city: String
    var country: String
    var checkIn: String
    var checkOut: String

    // "Thar Stars Desert Camp, Sam Sand Dunes Road, …" for the map search.
    // The city and country are added only when the address doesn't have them: said twice, Apple's map search
    // gives the middle of the town instead of the street.
    var place: String {
        ([address] + [city, country].filter { !address.localizedCaseInsensitiveContains($0) }).filter { !$0.isEmpty }.joined(separator: ", ")
    }
    var cityLine: String { [city, country].filter { !$0.isEmpty }.joined(separator: ", ") }
}

// The nearest hospital by car: {name, at, minutes, km}.
struct NearestHospital: Codable, Equatable, Sendable {
    var name: String
    var at: [Double]          // [lat, lng]
    var minutes: Int
    var km: Double
}

// The line under the hotel: warn = amber, unknown = couldn't be checked (no warning, no "all fine" either).
struct HospitalWarning: Codable, Equatable, Sendable {
    var warn: Bool
    var unknown: Bool = false
    var text: String
}

enum Booking {
    // A made-up confirmation for the sample button. Sam is a real village by the dunes near Jaisalmer, far from a
    // hospital; the camp and the booking number are invented, so no real business is named.
    static let sample = """
    Booking confirmed (sample)
    Thar Stars Desert Camp (sample)
    Sam Sand Dunes Road, Sam, Jaisalmer, Rajasthan 345001, India
    Check-in: Thu 3 Dec 2026, 2:00 PM
    Check-out: Mon 7 Dec 2026, 11:00 AM
    Guest: Julia · 1 room, 2 adults
    Booking number: SAMPLE-4821
    """

    static func prompt(_ text: String) -> String {
        """
        This is a hotel booking email. Find the hotel and where it is. Reply with JSON only:
        {"hotel": "...", "address": "street and town, as written", "city": "town or city", "country": "...", "checkIn": "YYYY-MM-DD", "checkOut": "YYYY-MM-DD"}
        Use "" for anything the email doesn't say. Copy names exactly; don't guess.
        EMAIL
        \(String(text.prefix(6000)))
        """
    }

    // The AI's answer -> the fields, or nil without a hotel and a city.
    static func read(_ aiText: String) -> BookingFields? {
        guard let open = aiText.firstIndex(of: "{"), let close = aiText.lastIndex(of: "}"), open < close,
              let object = try? JSONSerialization.jsonObject(with: Data(aiText[open...close].utf8)) as? [String: Any] else { return nil }
        let f = { (key: String) in (object[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        return checked(BookingFields(hotel: f("hotel"), address: f("address"), city: f("city"), country: f("country"), checkIn: f("checkIn"), checkOut: f("checkOut")))
    }

    // Trims the fields; nil without a hotel and a city (the same rule for the AI's structured answer).
    static func checked(_ b: BookingFields) -> BookingFields? {
        let t = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines) }
        let out = BookingFields(hotel: t(b.hotel), address: t(b.address), city: t(b.city), country: t(b.country), checkIn: t(b.checkIn), checkOut: t(b.checkOut))
        return out.hotel.isEmpty || out.city.isEmpty ? nil : out
    }

    // Without AI: the sample, or a simple confirmation where the hotel line comes before an address line
    // ("Street, Town, Country"). Returns the same shape as read(), or nil.
    static func readPlain(_ text: String) -> BookingFields? {
        let lines = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !has($0, "^(from|to|cc|date|sent|subject|reply-to):") && !has($0, "@[\\w.-]+\\.\\w+") && !has($0, "^-+ ?forwarded") } // not email headers
        guard let addrIx = lines.firstIndex(where: { $0.components(separatedBy: ",").count >= 3 && !has($0, "check-?in|check-?out|guest|booking") }), addrIx >= 1 else { return nil }
        guard let hotel = lines[..<addrIx].reversed().first(where: { !has($0, "confirm|booking|reservation") || (has($0, "sample") && has($0, "camp|hotel|inn|hostel")) }) else { return nil }
        let parts = lines[addrIx].components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        let country = parts[parts.count - 1].replacingOccurrences(of: "\\d+", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        let city = parts.dropLast().reversed()
            .map { $0.replacingOccurrences(of: "\\b[A-Z][a-z]+ \\d{5,6}$", with: "", options: .regularExpression)
                .replacingOccurrences(of: "\\d+", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !has($0, "rajasthan|state|province") && $0.split(separator: " ").count <= 3 && !has($0, "road|street|travessa|avenue|rua|lane") } ?? ""
        guard !city.isEmpty else { return nil }
        let date = { (pattern: String) -> String in
            guard let r = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return "" }
            return String(text[r]).replacingOccurrences(of: "^[^:]*:\\s*", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        }
        return BookingFields(hotel: hotel.replacingOccurrences(of: "^your stay at\\s+", with: "", options: [.regularExpression, .caseInsensitive]),
                             address: lines[addrIx], city: city, country: country,
                             checkIn: date("check-?in:\\s*[^\\n]+"), checkOut: date("check-?out:\\s*[^\\n]+"))
    }

    // "52 min", "1 h 5", "3 h"
    static func time(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        return h > 0 ? "\(h) h\(m > 0 ? " \(m)" : "")" : "\(m) min"
    }

    // nearest: the quickest drive, or nil. failed: the hospital search itself failed; found: hospitals found
    // but no drive time came back. Never says "no hospital" unless that's true.
    static func hospitalWarning(nearest: (name: String, minutes: Int)?, failed: Bool = false, found: Int = 0) -> HospitalWarning {
        if failed { return HospitalWarning(warn: false, unknown: true, text: "Couldn't check hospitals right now. Beacon tries again when you're online.") }
        guard let nearest else {
            if found > 0 { return HospitalWarning(warn: false, unknown: true, text: "\(found) hospitals within 60 km. Drive times couldn't be checked right now.") }
            return HospitalWarning(warn: true, text: "No hospital found within 60 km. Save the ambulance number and plan how you'd get help.")
        }
        if nearest.minutes > 30 { return HospitalWarning(warn: true, text: "No hospital within a 30-min drive. Nearest: \(nearest.name), \(time(nearest.minutes)) by car.") }
        return HospitalWarning(warn: false, text: "Nearest hospital: \(nearest.name), \(time(nearest.minutes)) by car.")
    }

    // Apple's search gives at most 25 places, so 25 means "25 or more".
    static let searchLimit = 25
    static func hospitalCount(_ count: Int?) -> String {
        guard let count else { return "Hospitals not checked yet" }
        return "\(count)\(count >= searchLimit ? "+" : "") \(count == 1 ? "hospital" : "hospitals") within 60 km"
    }

    // "3 Dec to 7 Dec 2026" from what the booking said; the city when it gave no dates.
    static func when(_ b: BookingFields) -> String {
        b.checkIn.isEmpty ? b.cityLine : "\(b.checkIn) to \(b.checkOut)"
    }

    private static func has(_ s: String, _ pattern: String) -> Bool {
        s.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

// Is the hotel inside one of the saved areas to avoid: the pack's, or the ones researched for the city she is in
// (never police data)? A hotel far from both gets "none saved" rather than a false "all clear".
enum HotelArea {
    enum Result: Equatable {
        case inside(SafetyZone)       // an Avoid or Careful zone, at any hour (she sleeps there)
        case outside(city: String)    // checked against that city's areas
        case noAreas                  // no areas saved near the hotel
    }

    static func check(_ at: GeoPoint, pack: SafetyPack, researched: [AvoidArea], city: String) -> Result {
        let fromPack = check(at, pack: pack)
        if case .inside = fromPack { return fromPack }
        // One zone per ring, in the pack's shape, so both are checked the same way.
        var here = pack
        here.city = city
        here.zones = researched.filter { !$0.isPolice }.flatMap { area in
            area.rings.map { SafetyZone(name: area.name, level: .avoid, polygon: $0, riskyFromHour: area.fromHour, riskyToHour: area.toHour,
                                        reasons: area.why.isEmpty ? [] : [area.why.hasSuffix(".") ? String(area.why.dropLast()) : area.why]) }
        }
        let fromCity = check(at, pack: here)
        if case .inside = fromCity { return fromCity }
        return fromPack == .noAreas ? fromCity : fromPack
    }

    static func check(_ at: GeoPoint, pack: SafetyPack) -> Result {
        let risky = pack.zones.filter { $0.level != .safer }
        let covered = risky.contains { zone in zone.polygon.contains { at.meters(to: GeoPoint(lat: $0[0], lng: $0[1])) < 30_000 } }
        guard covered else { return .noAreas }
        let inside = risky.filter { ZoneChecker.isInside(at, polygon: $0.polygon) }
        if let zone = inside.first(where: { $0.level == .avoid }) ?? inside.first { return .inside(zone) }
        return .outside(city: pack.city)
    }

    // Title and detail for the card.
    static func words(_ result: Result, hotelCity: String) -> (title: String, detail: String?) {
        switch result {
        case .inside(let zone):
            let night = zone.riskyFromHour != 0 || zone.riskyToHour != 24
            let what = zone.level == .avoid ? "an area to avoid" : "an area to be careful in"
            let reason = zone.reasons.first.map { ". \($0)." } ?? "."
            return ("Your hotel is in \(what)\(night ? " at night" : "")", "\(zone.name)\(reason) Come back by taxi to the door.")
        case .outside(let city):
            return ("Not in an area to avoid", "Checked against Beacon's areas for \(city)")
        case .noAreas:
            return ("No areas to avoid saved for \(hotelCity.isEmpty ? "this town" : hotelCity)", nil)
        }
    }
}
