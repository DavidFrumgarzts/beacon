import UIKit
import XCTest
@testable import Beacon

// "Where are you staying?", the first screen of setup's trip step: the website's words (web/live/js/onboard.js,
// `stay()`), only the choices that really work on an iPhone, and the picture from docs/design.
final class StayPageTests: XCTestCase {
    func testWordsMatchTheWebsite() throws {
        let web = String(decoding: try Repo.data("web/live/js/onboard.js"), as: UTF8.self)
        XCTAssertEqual(StayPage.title, "Where are\nyou staying?")
        XCTAssertTrue(web.contains("<h1>\(StayPage.title.replacingOccurrences(of: "\n", with: "<br>"))</h1>"))
        // No line under the headline, on the website or here: the headline stands alone.
        XCTAssertFalse(web.contains("Your home or your hotel"))
        XCTAssertTrue(web.contains("\"\(StayPage.description)\""), StayPage.description)
        XCTAssertTrue(web.contains("placeholder=\"\(StayPage.placeholder)\""))
        XCTAssertTrue(web.contains("aria-label=\"\(StayPage.fieldLabel)\""))
        XCTAssertTrue(web.contains(">\(StayPage.save)</button>"))
        XCTAssertTrue(web.contains(">\(StayChoice.typeAddress.label)</button>"))
        XCTAssertTrue(web.contains(">\(StayPage.skip)</button>"))
        let screen = String(decoding: try Repo.data("web/live/js/bookingscreen.js"), as: UTF8.self)
        XCTAssertTrue(screen.contains("\"\(StayPage.notFound)\""), "the website's words when the address is not on the map")
    }

    // The iPhone app cannot read mail: it offers pasting a booking and typing an address, never "in my email".
    func testOnlyChoicesThatWorkOnAnIPhone() {
        XCTAssertEqual(StayPage.choices, [.pasteBooking, .typeAddress])
        XCTAssertEqual(StayPage.choices.map(\.label), ["Paste my hotel booking", "Type my address"])
        // Every button; the first button's description (its ⓘ) is the only place "email" appears (she pastes it).
        for word in StayPage.choices.map(\.label) + [StayPage.pasteInstead, StayPage.save, StayPage.skip] {
            XCTAssertNil(word.range(of: "mail|google|sign in", options: [.regularExpression, .caseInsensitive]), word)
            XCTAssertNotEqual(word, word.uppercased(), "no all-caps labels")
        }
        XCTAssertEqual(StayPage.pasteNote, "Paste the confirmation email.")
    }

    func testItLooksLikeTheIntrosFirstScreenAndIsNeverRed() {
        XCTAssertEqual(StayPage.tint, .blue)
        XCTAssertEqual(StayPage.tint, IntroPages.all[0].tint)
        XCTAssertEqual(StayPage.title.split(separator: "\n").count, 2, "the headline is two lines")
    }

    func testTheTypedAddressIsTrimmedAndShortened() {
        XCTAssertEqual(StayPage.cleaned("  Rua do Lavradio 71, Rio de Janeiro, Brazil \n"), "Rua do Lavradio 71, Rio de Janeiro, Brazil")
        XCTAssertEqual(StayPage.cleaned(String(repeating: "a", count: 300)).count, 200)
        XCTAssertFalse(StayPage.canSave("")); XCTAssertFalse(StayPage.canSave("  \n ")); XCTAssertTrue(StayPage.canSave("Rua do Lavradio 71"))
    }

    func testASuggestionFillsTheFieldWithItsWholeAddress() {
        XCTAssertEqual(StayPage.suggestionLabel(title: "100 Main St", subtitle: "New Haven, CT"), "100 Main St, New Haven, CT")
        XCTAssertEqual(StayPage.suggestionLabel(title: "New Haven", subtitle: ""), "New Haven")
    }

    func testWhatItSaysWhileCheckingAndWhenItFails() {
        XCTAssertEqual(StayPage.checking(stage: 1), "Finding your address on the map…")
        XCTAssertEqual(StayPage.checking(stage: 2), "Looking for hospitals around it…")
        XCTAssertEqual(StayPage.checking(stage: 3), "Checking the drive to the nearest hospital…")
        XCTAssertEqual(StayPage.failure(online: true), "Beacon couldn't find that address on the map. Try adding the city and country.")
        XCTAssertEqual(StayPage.failure(online: false), "Beacon needs a connection to find your address on the map.")
    }

    // A typed address is saved in the shape of a checked booking, so Home, Safe walk and the result screen use it as they are.
    func testATypedAddressIsSavedLikeABooking() throws {
        let fields = StayPage.fields(" Rua do Lavradio 71, Rio ", city: "Rio de Janeiro", country: "Brazil")
        XCTAssertEqual(fields.hotel, "Rua do Lavradio 71, Rio"); XCTAssertEqual(fields.address, fields.hotel)
        XCTAssertEqual(fields.cityLine, "Rio de Janeiro, Brazil"); XCTAssertEqual(fields.checkIn, "")
        XCTAssertEqual(StayPage.fields("Somewhere").city, "")

        var check = BookingCheck(booking: fields, at: [-22.9120, -43.1830], countryCode: "br", hospitalCount: 3, nearest: nil,
                                 warning: HospitalWarning(warn: false, text: ""), aiSource: nil, sample: false, savedAt: 1, exact: true, typed: true)
        // The street was found: it is the one saved place Safe walk goes back to.
        let home = try XCTUnwrap(BookingStore.hotel(for: check))
        XCTAssertEqual(home.name, "Rua do Lavradio 71, Rio")
        // It survives saving, and a booking saved before this screen existed still reads (typed is simply missing).
        let data = try JSONEncoder().encode(check)
        XCTAssertEqual(try JSONDecoder().decode(BookingCheck.self, from: data).typed, true)
        let old = try XCTUnwrap(String(data: data, encoding: .utf8)).replacingOccurrences(of: "\"typed\":true,", with: "").replacingOccurrences(of: ",\"typed\":true", with: "")
        XCTAssertNil(try JSONDecoder().decode(BookingCheck.self, from: Data(old.utf8)).typed)
        // Only the town was found: not a place to walk back to, and the result says so.
        check.exact = false
        XCTAssertNil(BookingStore.hotel(for: check))
        XCTAssertEqual(StayPage.notExact(city: "Rio de Janeiro"), "From the middle of Rio de Janeiro: Beacon found the town, not the street.")
        XCTAssertEqual(StayPage.notExact(city: ""), "From the middle of the area the map found, not your street.")
        XCTAssertEqual(StayPage.needsStreet, "Beacon needs the street and number for this, and to walk you back there.")
        XCTAssertEqual(StayPage.resultDetail, "The address you typed")
    }

    // The trip step is still third, between her people and "Getting ready", and Skip goes on to the next step.
    func testTheTripStepOpensOnThisScreenAndSkipGoesOn() {
        XCTAssertEqual(OnboardingStep.allCases, [.intro, .contacts, .trip, .getReady])
        XCTAssertEqual(OnboardingSteps.next(.trip), .getReady)
        XCTAssertEqual(OnboardingSteps.previous(.getReady), .trip)
        XCTAssertTrue(OnboardingSteps.canContinue(.trip, contactCount: 1))
    }

    // The picture is in the app and is the one in docs/design.
    func testThePictureIsInTheAppAndMatchesTheOriginal() throws {
        XCTAssertEqual(StayPage.imageName, "intro_5_stay")
        XCTAssertNotNil(UIImage(named: StayPage.imageName), "intro_5_stay is missing from Assets.xcassets")
        XCTAssertEqual(try Repo.data("ios/Beacon/Assets.xcassets/intro_5_stay.imageset/onb-\(StayPage.art).png"),
                       try Repo.data("docs/design/onboarding-figures/full_scenes/onb-\(StayPage.art).png"), "intro_5_stay is out of date: run sh ios/scripts/sync-intro.sh")
    }
}
