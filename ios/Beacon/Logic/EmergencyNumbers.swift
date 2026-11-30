import Foundation

// PURE LOGIC: the emergency numbers for the country you're in, from its two-letter code. Same table as
// web/js/emergency.js. Where a country isn't listed, 112: it reaches emergency services from most mobile
// phones in most of the world, and the screens say the number wasn't checked for this country.
struct EmergencyNumbers: Equatable, Sendable {
    var police: String
    var ambulance: String
    var known: Bool

    private static func same(_ n: String) -> (String, String) { (n, n) }
    private static let eu112 = ["at", "be", "bg", "hr", "cy", "cz", "dk", "ee", "fi", "fr", "de", "gr", "hu", "ie", "it", "lv", "lt", "lu", "mt", "nl",
                                "pl", "pt", "ro", "sk", "si", "es", "se", "is", "no", "ch", "li", "ru", "ua", "tr"]
    private static let table: [String: (String, String)] = {
        var t: [String: (String, String)] = [
            "us": same("911"), "ca": same("911"), "mx": same("911"), "ar": same("911"), "ph": same("911"),
            "gb": same("999"), "au": same("000"), "nz": same("111"),
            "br": ("190", "192"), "jp": ("110", "119"), "cn": ("110", "120"),
            "il": ("100", "101"), "eg": ("122", "123"), "th": ("191", "1669"),
            "za": ("10111", "10177"), "co": same("123"), "pe": ("105", "106"), "cl": ("133", "131"),
            "id": ("110", "118"), "vn": ("113", "115"), "ae": ("999", "998"),
            "sg": ("999", "995"), "kr": ("112", "119"), "ma": ("19", "15"), "in": ("112", "108"),
        ]
        for cc in eu112 { t[cc] = same("112") }
        return t
    }()

    static func forCountry(_ code: String) -> EmergencyNumbers {
        guard let n = table[code.lowercased()] else { return EmergencyNumbers(police: "112", ambulance: "112", known: false) }
        return EmergencyNumbers(police: n.0, ambulance: n.1, known: true)
    }

    // The numbers to show: for where the phone is; before Beacon knows that, for the country of her saved
    // booking; otherwise 112. Both are two-letter country codes ("" when not known).
    static func here(phone: String = "", booking: String = "") -> EmergencyNumbers {
        forCountry(phone.isEmpty ? booking : phone)
    }
}
