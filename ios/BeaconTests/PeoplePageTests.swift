import UIKit
import XCTest
@testable import Beacon

// Her people in setup, one question per screen, and "Getting <city> ready": the website's words and order
// (web/live/js/onboard.js, `people()` and `ready()`), and the two pictures from docs/design.
final class PeoplePageTests: XCTestCase {
    private func web() throws -> String { String(decoding: try Repo.data("web/live/js/onboard.js"), as: UTF8.self) }
    private func br(_ title: String) -> String { title.replacingOccurrences(of: "\n", with: "<br>") }

    func testEveryQuestionHasTheWebsitesWords() throws {
        let web = try web()
        XCTAssertTrue(web.contains("h: \"\(br(PeoplePage.title(.me)))\""), PeoplePage.title(.me))
        XCTAssertTrue(web.contains("h: \"\(br(PeoplePage.title(.who)))\""), PeoplePage.title(.who))
        XCTAssertEqual(PeoplePage.title(.phone, their: "Mom"), "What's Mom's\nnumber?")
        XCTAssertTrue(web.contains("h: `What's ${esc(their)}'s<br>number?`"))
        XCTAssertTrue(web.contains("<h1>\(PeoplePage.title(.list))</h1>"))
        for question in [PeopleQuestion.me, .who, .phone] {
            XCTAssertTrue(web.contains("placeholder=\"\(PeoplePage.placeholder(question))\""), PeoplePage.placeholder(question))
            XCTAssertTrue(web.contains("aria-label=\"\(PeoplePage.fieldLabel(question))\""), PeoplePage.fieldLabel(question))
            XCTAssertEqual(PeoplePage.title(question, their: "Mom").split(separator: "\n").count, 2, "the headline is two lines")
        }
        XCTAssertTrue(web.contains("btn: \"\(PeoplePage.button(.me))\""))
        XCTAssertEqual(PeoplePage.button(.phone, their: "Mom"), "Add Mom")
        XCTAssertTrue(web.contains("btn: `Add ${esc(their)}`"))
        for word in [PeoplePage.pick, PeoplePage.back, PeoplePage.remove, PeoplePage.textLink, PeoplePage.copyLink, PeoplePage.button(.list), PeoplePage.more] {
            XCTAssertTrue(web.contains(">\(word)</button>"), word)
        }
        XCTAssertTrue(web.contains("\"\(PeoplePage.copied)\""))
        XCTAssertEqual(PeoplePage.familyTitle(["Mom", "Dad"]), "Send Mom and Dad the Beacon Family app")
        XCTAssertTrue(web.contains("Send ${esc(joinNames(store.contacts.map((c) => c.name)))} the Beacon Family app"))
        XCTAssertTrue(web.contains("\"\(PeoplePage.description)\""))
    }

    // One question at a time, in the website's order, and Back only where the website has it.
    func testTheOrderOfTheQuestions() {
        XCTAssertEqual(PeoplePage.first(name: "", contacts: 0), .me)
        XCTAssertEqual(PeoplePage.first(name: "  ", contacts: 2), .me)
        XCTAssertEqual(PeoplePage.first(name: "Noa", contacts: 0), .who)
        XCTAssertEqual(PeoplePage.first(name: "Noa", contacts: 1), .list)
        XCTAssertEqual(PeoplePage.afterName(contacts: 0), .who)
        XCTAssertEqual(PeoplePage.afterName(contacts: 1), .list)
        XCTAssertEqual(PeopleQuestion.allCases.map(PeoplePage.back), [nil, .me, .who, nil])
    }

    func testWhatItSaysWhenAnAnswerCantBeUsed() throws {
        let web = try web()
        let notes = [PeoplePage.problem(.me, answer: " "), PeoplePage.problem(.who, answer: ""), PeoplePage.problem(.phone, answer: "2025550101")]
        for note in notes { XCTAssertTrue(web.contains("note = \"\(try XCTUnwrap(note))\""), note ?? "") }
        XCTAssertNil(PeoplePage.problem(.me, answer: "Noa"))
        XCTAssertNil(PeoplePage.problem(.who, answer: "Mom"))
        XCTAssertNil(PeoplePage.problem(.phone, answer: "+1 202 555 0101"))
        XCTAssertNotNil(PeoplePage.problem(.phone, answer: "+12"))
    }

    // Still at least one person before setup goes on: an SOS that goes to nobody is worse than no app.
    func testSetupStillNeedsOnePerson() {
        XCTAssertFalse(OnboardingSteps.canContinue(.contacts, contactCount: 0))
        XCTAssertTrue(OnboardingSteps.canContinue(.contacts, contactCount: 1))
    }

    func testGettingReadyHasTheWebsitesWords() throws {
        let web = try web()
        XCTAssertEqual(ReadyPage.title(city: "Chicago"), "Getting\nChicago ready")
        XCTAssertEqual(ReadyPage.title(city: ""), "Getting\nyour city ready")
        XCTAssertTrue(web.contains("Getting<br>${esc(name)} ready"))
        XCTAssertTrue(web.contains("name = c.name || \"your city\""))
        XCTAssertEqual(ReadyPage.button(city: "Chicago"), "Start exploring Chicago")
        XCTAssertEqual(ReadyPage.button(city: ""), "Start exploring")
        XCTAssertTrue(web.contains("Start exploring${c.name ? ` ${esc(c.name)}` : \"\"}"))
        XCTAssertTrue(web.contains("<p>\(ReadyPage.locationOff)</p>"))
        XCTAssertTrue(web.contains("\"\(ReadyPage.description)\""))
    }

    // The two screens are never red, and each has its own tint, as on the website.
    func testTintsAreTheWebsites() throws {
        let web = try web()
        XCTAssertEqual(PeoplePage.tint, .green); XCTAssertEqual(ReadyPage.tint, .amber)
        XCTAssertTrue(web.contains("\"#E4F4EC\", \"#BFE6D2\", \"\(PeoplePage.art)\""))
        XCTAssertTrue(web.contains("\"#FFEBDA\", \"#FFD5AE\", \"\(ReadyPage.art)\""))
    }

    func testThePicturesAreInTheAppAndMatchTheOriginals() throws {
        for (name, art) in [(PeoplePage.imageName, PeoplePage.art), (ReadyPage.imageName, ReadyPage.art)] {
            XCTAssertNotNil(UIImage(named: name), "\(name) is missing from Assets.xcassets")
            XCTAssertEqual(try Repo.data("ios/Beacon/Assets.xcassets/\(name).imageset/onb-\(art).png"),
                           try Repo.data("docs/design/onboarding-figures/full_scenes/onb-\(art).png"), "\(name) is out of date: run sh ios/scripts/sync-intro.sh")
        }
    }
}
