import UIKit
import XCTest
@testable import Beacon

// The scam photo check: the same rules as web/js/scams.js and web/js/cityscams.js.
final class ScamCheckTests: XCTestCase {
    private let rio = ScamCheck.scams(forCity: "Rio de Janeiro")

    func testRioHasItsSavedScamsAndOtherCitiesHaveNone() {
        XCTAssertEqual(rio.count, 4)
        XCTAssertEqual(ScamCheck.scams(forCity: "Bucharest").first?.id, "zero-commission-exchange")
        XCTAssertTrue(ScamCheck.scams(forCity: "Jaipur").isEmpty)
    }

    func testPromptListsEveryScamByIdAndAsksForJson() {
        let prompt = ScamCheck.matchPrompt(city: "Rio de Janeiro", scams: rio)
        for scam in rio { XCTAssertTrue(prompt.contains("\(scam.id): \(scam.title)")) }
        XCTAssertTrue(prompt.contains("\"match\":\"<id or none>\""))
    }

    func testReadsTheModelsPick() {
        let text = "Sure! ```json\n{\"match\":\"street-money-changers\",\"seen\":\"a man offering dollars\",\"kind\":\"Money\"}\n```"
        let m = ScamCheck.readMatch(text, scams: rio)
        XCTAssertEqual(m?.warning?.id, "street-money-changers")
        XCTAssertEqual(m?.seen, "a man offering dollars")
        let v = ScamCheck.verdict(for: m!)
        XCTAssertEqual(v.level, .walk)   // the saved level (Avoid), not the AI's opinion
        XCTAssertEqual(v.why, "Street money changers, reported in Copacabana and Centro sidewalks.")
    }

    func testNoneOrAnUnknownIdIsNoKnownScamWithTheKindsTip() {
        let m = ScamCheck.readMatch("{\"match\":\"none\",\"seen\":\"a menu\",\"kind\":\"Shop\"}", scams: rio)!
        XCTAssertNil(m.warning)
        let v = ScamCheck.verdict(for: m)
        XCTAssertEqual(v.level, .unknown)
        XCTAssertEqual(v.whatToDo, "Check the amount on the card machine before you pay.")
        XCTAssertEqual(ScamCheck.readMatch("{\"match\":\"x\",\"kind\":\"Boat\"}", scams: rio)?.kind, "Other")
    }

    func testUnreadableAnswersAreNil() {
        XCTAssertNil(ScamCheck.readMatch("I can't see the photo", scams: rio))
        XCTAssertNil(ScamCheck.readMatch("{\"seen\":\"a taxi\"}", scams: rio))
        XCTAssertNil(ScamCheck.readMatch("{not json}", scams: rio))
    }

    func testWordsMatchTheSavedSignsWithNoAi() {
        XCTAssertEqual(ScamCheck.judge(text: "A driver approaches you inside the terminal", scams: rio).warning?.id, "unofficial-airport-taxis")
        XCTAssertEqual(ScamCheck.judge(text: "A driver approaches you inside the terminal", scams: rio).level, .careful)
        // Two shared words are enough without a whole phrase.
        XCTAssertEqual(ScamCheck.judge(text: "guy wants to tie a bracelet, says it's free", scams: rio).warning?.id, "free-bracelet")
        // Words alone never say it's fine: nothing matches -> no known scam, with a tip.
        let none = ScamCheck.judge(text: "a bakery", kind: "Ticket", scams: rio)
        XCTAssertEqual(none.level, .unknown)
        XCTAssertEqual(none.whatToDo, "Buy tickets only at the official counter.")
    }

    func testWordsDropShortAndCommonOnes() {
        XCTAssertEqual(ScamCheck.words("The 100% commission, for YOU at 4.20"), ["100%", "commission"])
    }

    func testOriginSaysWhereTheWarningComesFrom() {
        XCTAssertEqual(ScamCheck.origin(rio[0], city: "Rio de Janeiro"), "From reports saved for Rio de Janeiro · 3 reports")
        var memory = rio[0]; memory.fromMemory = true
        XCTAssertEqual(ScamCheck.origin(memory, city: "Rio de Janeiro"), "From what AI knows about Rio de Janeiro. Not checked against reports.")
    }

    func testResearchedScamsFromTheWebDecode() throws {
        let json = #"{"title":"Fake ATM helper","kind":"Money","level":"Avoid","looksLike":["someone offers to help at the ATM"],"whatToDo":"Cancel and walk away."}"#
        let w = try JSONDecoder().decode(ScamWarning.self, from: Data(json.utf8))
        XCTAssertEqual(w.id, "fake-atm-helper")
        XCTAssertEqual(ScamCheck.judge(text: "Someone offers to help at the ATM", scams: [w]).level, .walk)
    }

    func testModesMatchTheWebFeatureMap() {
        XCTAssertEqual(AiMode.of("scan"), .preferOnDevice)
        XCTAssertEqual(AiMode.of("cityScams"), .onlyInCloud)
        XCTAssertEqual(AiMode.of("checkin"), .onlyOnDevice)
        XCTAssertEqual(AiMode.of("something new"), .onlyOnDevice)
        XCTAssertEqual(AiMode.source(ranOnDevice: true), "on_device")
        XCTAssertNil(AiMode.source(ranOnDevice: nil))
    }

    func testAiLogKeepsTheNewest20WithNoText() {
        let saved = UserDefaults.standard.data(forKey: AiLog.key)
        defer { UserDefaults.standard.set(saved, forKey: AiLog.key) }
        UserDefaults.standard.removeObject(forKey: AiLog.key)
        for i in 0..<25 { AiLog.record(feature: "scan\(i)", source: "in_cloud", mode: "prefer_on_device") }
        XCTAssertEqual(AiLog.entries.count, 20)
        XCTAssertEqual(AiLog.entries.first?.feature, "scan24")
    }

    func testPhotosShrinkToAtMost1024Pixels() {
        XCTAssertEqual(SmallJpeg.size(for: CGSize(width: 4032, height: 3024)), CGSize(width: 1024, height: 768))
        XCTAssertEqual(SmallJpeg.size(for: CGSize(width: 800, height: 600)), CGSize(width: 800, height: 600))
        let big = UIGraphicsImageRenderer(size: CGSize(width: 2000, height: 1000)).image { ctx in UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 2000, height: 1000)) }
        let data = SmallJpeg.make(big)
        let back = data.flatMap(UIImage.init(data:))
        XCTAssertEqual(back.map { $0.size.width * $0.scale }, 1024)
    }
}
