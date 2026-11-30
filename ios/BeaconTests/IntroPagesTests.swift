import UIKit
import XCTest
@testable import Beacon

// The picture intro before setup: the same four screens, words and numbers as the website (web/live/js/intro.js).
final class IntroPagesTests: XCTestCase {
    func testFourPagesInOrderWithTheWebsitesWords() {
        XCTAssertEqual(IntroPages.all.map(\.art), ["1-walk", "2-nosignal", "4-sos", "3-people"]) // the family screen is last
        XCTAssertEqual(IntroPages.all.map(\.title), ["Walk back\nthe safe way", "Help that works\nwith no signal", "One hold\nsends your SOS", "Your people can\ncheck on you"])
        XCTAssertEqual(IntroPages.all[0].text, "Beacon marks the areas to avoid at night and walks you around them, on busy, lit streets.")
        XCTAssertEqual(IntroPages.all[2].text, "Your location goes to the people you trust, and the police number is one tap away.")
        for page in IntroPages.all {
            XCTAssertEqual(page.title.split(separator: "\n").count, 2, "the headline is two lines")
            XCTAssertFalse(page.text.isEmpty); XCTAssertFalse(page.description.isEmpty)
        }
    }

    // Every word on the website's intro is here, and nothing else.
    func testWordsMatchTheWebsite() throws {
        let web = String(decoding: try Repo.data("web/live/js/intro.js"), as: UTF8.self)
        for page in IntroPages.all {
            XCTAssertTrue(web.contains("title: \"\(page.title.replacingOccurrences(of: "\n", with: "<br>"))\""), page.title)
            XCTAssertTrue(web.contains("text: \"\(page.text)\""), page.text)
            XCTAssertTrue(web.contains("alt: \"\(page.description)\""), page.description)
            if let ask = page.ask { XCTAssertTrue(web.contains("ask: \"\(ask)\""), ask) }
        }
        XCTAssertEqual(IntroPages.all.map(\.art), web.components(separatedBy: "{ art: \"").dropFirst().map { String($0.prefix { $0 != "\"" }) }, "same order as the website")
    }

    // A screen asks for what it needs right there: the first for her location, the last leads into her people.
    func testWhatEachScreenAsksFor() {
        XCTAssertEqual(IntroPages.all.map(\.needs), [.location, nil, nil, .people])
        XCTAssertEqual(IntroPages.all.map(\.ask), ["Allow location", nil, nil, "Add your people"])
        XCTAssertEqual(IntroPages.locationOffNote, "Location is off. You can turn it on later in Settings.")
        XCTAssertEqual(IntroPages.noteSeconds, 1.8)
    }

    func testRedIsOnlyOnTheSosScreen() {
        XCTAssertEqual(IntroPages.all.map(\.tint), [.blue, .amber, .red, .green])
        XCTAssertEqual(IntroPages.all.filter { $0.tint == .red }.map(\.art), ["4-sos"])
    }

    func testTheFamilyScreenHasNoTravelerLayer() {
        XCTAssertEqual(IntroPages.all[3].art, "3-people")
        XCTAssertEqual(IntroPages.all[3].layers, [.objects, .people])
        for index in [0, 1, 2] { XCTAssertEqual(IntroPages.all[index].layers, [.objects, .people, .traveler]) }
    }

    func testLayerSpeedsAndSlide() {
        XCTAssertEqual(IntroLayer.objects.speed, 0); XCTAssertEqual(IntroLayer.people.speed, 0.22); XCTAssertEqual(IntroLayer.traveler.speed, 0.42)
        XCTAssertEqual(IntroLayer.allCases.map(\.fadeDelay), [0, 0.12, 0.24])
        // Centered: nothing moves. Half a page away on a 400 pt screen: the traveler is 84 pt off, the things stay.
        XCTAssertEqual(IntroPages.slide(.traveler, page: 1, scroll: 1, width: 400), 0)
        XCTAssertEqual(IntroPages.slide(.traveler, page: 1, scroll: 0.5, width: 400), 84, accuracy: 0.001)
        XCTAssertEqual(IntroPages.slide(.people, page: 0, scroll: 0.5, width: 400), -44, accuracy: 0.001)
        XCTAssertEqual(IntroPages.slide(.objects, page: 2, scroll: 0.5, width: 400), 0)
    }

    func testTintBlendAndPageFollowTheScroll() {
        XCTAssertEqual(IntroPages.page(at: 0.4), 0); XCTAssertEqual(IntroPages.page(at: 0.6), 1)
        XCTAssertEqual(IntroPages.page(at: -0.3), 0); XCTAssertEqual(IntroPages.page(at: 3.4), 3)
        var blend = IntroPages.blend(at: 1.25)
        XCTAssertEqual(blend.from, 1); XCTAssertEqual(blend.to, 2); XCTAssertEqual(blend.share, 0.25, accuracy: 0.001)
        blend = IntroPages.blend(at: 3.2) // pulled past the last page: the tint stays
        XCTAssertEqual(blend.from, 3); XCTAssertEqual(blend.to, 3)
        blend = IntroPages.blend(at: -0.2) // pulled before the first
        XCTAssertEqual(blend.from, 0); XCTAssertEqual(blend.share, 0)
        XCTAssertEqual(IntroPages.inView(at: 0), [0]); XCTAssertEqual(IntroPages.inView(at: 1.5), [1, 2])
    }

    // Every layer a page names is in the app, and is the picture in docs/design (the empty traveler layer of the family screen is not).
    func testPicturesAreInTheAppAndMatchTheOriginals() throws {
        var count = 0
        for page in IntroPages.all {
            for layer in page.layers {
                let name = page.imageName(layer), file = "onb-\(page.art)-\(layer.rawValue).png"
                XCTAssertNotNil(UIImage(named: name), "\(name) is missing from Assets.xcassets")
                XCTAssertEqual(try Repo.data("ios/Beacon/Assets.xcassets/\(name).imageset/\(file)"), try Repo.data("docs/design/onboarding-figures/layers/\(file)"), "\(name) is out of date: run sh ios/scripts/sync-intro.sh")
                count += 1
            }
        }
        XCTAssertEqual(count, 11)
        XCTAssertEqual(IntroPages.all[0].imageName(.traveler), "intro_1_walk_traveler")
    }

    func testSetupStartsWithTheIntroThenAsks() {
        XCTAssertEqual(OnboardingStep.allCases.first, .intro)
        XCTAssertEqual(OnboardingSteps.next(.intro), .contacts) // "Add your people", and also where Skip leads
        // No separate location step: the intro's first screen asks for it.
        XCTAssertEqual(OnboardingStep.allCases, [.intro, .contacts, .trip, .getReady])
    }
}
