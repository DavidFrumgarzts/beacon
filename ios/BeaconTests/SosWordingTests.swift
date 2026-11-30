import XCTest
@testable import Beacon

// The SOS message writer always returns a usable sentence, and the iOS "sent" screen never claims
// more than what really happened.
final class SosWordingTests: XCTestCase {
    private let noa = UserProfile(name: "Noa")

    func testWriterUsesTheAiSentence() async {
        let writer = SosMessageWriter(ask: { _ in AiAnswer(text: " \"Noa is being followed by a man in a grey hoodie.\" ", ranOnDevice: true) })
        let sentence = await writer.write(profile: noa, note: "guy following me, grey hoodie")
        XCTAssertEqual(sentence, .init(text: "Noa is being followed by a man in a grey hoodie.", ranOnDevice: true))
    }

    func testWriterFallsBackToThePlainSentence() async {
        struct NoModel: Error {}
        let failing = SosMessageWriter(ask: { _ in throw NoModel() })
        let failed = await failing.write(profile: noa, note: "being followed")
        XCTAssertEqual(failed, .init(text: "Noa needs help: being followed.", ranOnDevice: nil))
        let rambling = SosMessageWriter(ask: { _ in AiAnswer(text: String(repeating: "word ", count: 200), ranOnDevice: false) })
        let rambled = await rambling.write(profile: noa, note: "lost")
        XCTAssertNil(rambled.ranOnDevice)
    }

    func testWriterDoesNotCallTheModelForAnEmptyNote() async {
        let writer = SosMessageWriter(ask: { _ in XCTFail("no AI call for an empty note"); return AiAnswer(text: "x", ranOnDevice: true) })
        let sentence = await writer.write(profile: noa, note: "  ")
        XCTAssertEqual(sentence.text, "Noa needs help.")
    }

    func testPromptNeverContainsLocationOrNumbers() {
        let prompt = SosPrompt.build(profile: UserProfile(name: "Noa", pronoun: .she), note: "followed since the bar")
        XCTAssertTrue(prompt.contains("Note from Noa: \"followed since the bar\""))
        XCTAssertTrue(prompt.contains("Use \"she\" and \"her\""))
        XCTAssertFalse(prompt.contains("190")); XCTAssertFalse(prompt.contains("maps.google"))
    }

    func testSentOnlyWhenAPhoneWasSentTheAlert() {
        let names = ["Mom", "Dad"]
        let sent = SosPathWording.summarize(names: names, alert: .sent(2), link: .upToDate)
        XCTAssertEqual(sent.headline, "Alert sent to 2 phones"); XCTAssertTrue(sent.sent)
        XCTAssertTrue(sent.lines.contains("Live link is up to date."))
        XCTAssertFalse(sent.headline.contains("know")) // Beacon can never say a contact knows
        XCTAssertEqual(SosPathWording.summarize(names: names, alert: .sent(1), link: .upToDate).headline, "Alert sent to 1 phone")

        // Accepted by the server but no phone has alerts on: that is not "sent".
        for path in [AlertPath.sent(0), .nobody] {
            let none = SosPathWording.summarize(names: names, alert: path, link: .upToDate)
            XCTAssertEqual(none.headline, "Your SOS didn't reach anyone"); XCTAssertFalse(none.sent)
        }
        let waiting = SosPathWording.summarize(names: names, alert: .waiting, link: .savedOnPhone)
        XCTAssertEqual(waiting.headline, "Not sent yet"); XCTAssertFalse(waiting.sent)
        XCTAssertTrue(waiting.lines[0].contains("needs internet"))
        XCTAssertTrue(waiting.lines.contains("Saved on your phone. The live link updates when you have signal."))

        let test = SosPathWording.summarize(names: names, alert: .testMode, link: .failed)
        XCTAssertEqual(test.headline, "Test mode: nothing was sent"); XCTAssertFalse(test.sent)

        let off = SosPathWording.summarize(names: names, alert: .sent(1), link: .off)
        XCTAssertEqual(off.lines.last, "Live link isn't available. Family can't follow you live.")

        let nobody = SosPathWording.summarize(names: [], alert: .sent(1), link: .upToDate)
        XCTAssertEqual(nobody.headline, "No one to send to yet"); XCTAssertFalse(nobody.sent)
    }

    func testEndedSaysWhetherTheAlertWent() {
        XCTAssertEqual(SosPathWording.ended(.sent(1)), "Alert sent: your SOS is over.")
        for path in [AlertPath.sent(0), .nobody, .notSent] { XCTAssertTrue(SosPathWording.ended(path).contains("didn't reach anyone")) }
        XCTAssertTrue(SosPathWording.ended(.waiting).contains("when you're back online"))
    }

    @MainActor
    func testImOkSaysWhenItWasNotSent() {
        XCTAssertEqual(CheckIn.result(.sent(1), testMode: false), "\"I'm OK\" was sent to 1 phone.")
        for outcome in [FamilyAlerts.Outcome.sent(0), .nobody, .offline] { XCTAssertTrue(CheckIn.result(outcome, testMode: false).hasPrefix("Not sent.")) }
        XCTAssertTrue(CheckIn.result(.sent(0), testMode: true).hasPrefix("Test mode"))
    }
}
