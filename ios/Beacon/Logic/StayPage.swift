import Foundation

// PURE LOGIC: "Where are you staying?", the first screen of setup's trip step, as plain data: its words, its
// picture, its two choices and what it says while an address is checked or when that fails.
// Port of `stay()` in web/live/js/onboard.js and `checkAddress` in web/live/js/bookingflow.js. The website's first
// choice reads Gmail in the browser; the iPhone app cannot read mail, so here it is "Paste my hotel booking",
// which opens the booking check she can paste into. The screen is Features/Onboarding/StayStep.swift.
// Tested in StayPageTests.

// What she can tap, top to bottom. Skip is always there too.
enum StayChoice: CaseIterable, Sendable {
    case pasteBooking   // opens "Check your hotel" in setup, where she pastes the confirmation
    case typeAddress    // shows the address field on this screen

    var label: String {
        switch self {
        case .pasteBooking: "Paste my hotel booking"
        case .typeAddress: "Type my address"
        }
    }
}

enum StayPage {
    static let art = "5-stay"
    static let imageName = "intro_5_stay"   // one whole picture, no layers (copied in by ios/scripts/sync-intro.sh)
    static let tint = IntroTint.blue        // the same blue as the intro's first screen; red is never used here
    static let title = "Where are\nyou staying?"
    // Both halves are carried out for a typed address: it becomes the one saved place Safe walk goes back to
    // (when the map finds its street), and the drive to the nearest hospital is checked.
    static let text = "Your home or your hotel. Beacon saves the way back there and checks how far the nearest hospital is."
    static let description = "The traveler arrives with a suitcase at a small hotel next to a house, under a map pin with a home on it."

    static let choices = StayChoice.allCases
    static let pasteNote = "Paste the confirmation email. Beacon reads it on this iPhone."
    static let placeholder = "Street and number, city, country"
    static let fieldLabel = "Your address"
    static let save = "Save this address"
    static let pasteInstead = "Paste my booking instead"
    static let skip = "Skip"

    static let notFound = "Beacon couldn't find that address on the map. Try adding the city and country."
    static let needsConnection = "Beacon needs a connection to find your address on the map."

    // What she typed, as it goes to the map search: trimmed, at most 200 characters (as on the website).
    static func cleaned(_ address: String) -> String {
        String(address.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func canSave(_ address: String) -> Bool { !cleaned(address).isEmpty }

    // Why the check gave nothing: without a connection the map can't be asked at all.
    static func failure(online: Bool) -> String { online ? notFound : needsConnection }

    // Under the button while the check runs. The stages are BookingFlow's: 1 map, 2 hospitals, 3 drive.
    static func checking(stage: Int) -> String {
        switch stage {
        case ...1: "Finding your address on the map…"
        case 2: "Looking for hospitals around it…"
        default: "Checking the drive to the nearest hospital…"
        }
    }

    // A typed address in the shape of a checked booking: the address is its name, there are no dates, and the
    // town and country are the ones the map gave ("" when it gave none). No AI reads anything.
    static func fields(_ address: String, city: String = "", country: String = "") -> BookingFields {
        let typed = cleaned(address)
        return BookingFields(hotel: typed, address: typed, city: city, country: country, checkIn: "", checkOut: "")
    }

    // On the result screen, in place of a booking's town and dates.
    static let resultDetail = "The address you typed"

    // The map found a town or an area but not the street: said under the hospital line.
    static func notExact(city: String) -> String {
        city.isEmpty ? "From the middle of the area the map found, not your street." : "From the middle of \(city): Beacon found the town, not the street."
    }
    // …and what that means for the rest: no area check, and it is not saved as the place to walk back to.
    static let needsStreet = "Beacon needs the street and number for this, and to walk you back there."
}
