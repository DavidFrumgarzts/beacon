import XCTest
@testable import Beacon

// The beacon:// links can only open screens, and the Live Activities never claim more than Beacon knows.
final class LiveActivityTests: XCTestCase {
    private func link(_ text: String) -> DeepLink? { URL(string: text).flatMap { DeepLink($0) } }

    func testLinksAreReadExactly() {
        XCTAssertEqual(link("beacon://home"), .home)
        XCTAssertEqual(link("beacon://sos"), .sos)
        XCTAssertEqual(link("BEACON://SOS/"), .sos)
        XCTAssertEqual(link("beacon://sos?send=1&start=true"), .sos) // the query is ignored
        for link in DeepLink.allCases { XCTAssertEqual(DeepLink(link.url), link) }
        for bad in ["https://sos", "beacon://", "beacon://police", "beacon://sos/start", "beacon:sos"] { XCTAssertNil(link(bad), bad) }
    }

    func testLinksOnlyOpenScreens() {
        XCTAssertEqual(DeepLink.sos.screens, [])                                  // Home, where she still has to hold
        XCTAssertEqual(DeepLink.home.screens, []); XCTAssertEqual(DeepLink.ok.screens, [])
        XCTAssertEqual(link("beacon://ask?q=hello")?.screens, [.ask("")])         // a link can't ask for her
    }

    // Goes through the real inbox with the app running, like a tap on a widget.
    @MainActor
    func testNoLinkOrShortcutStartsAnSos() async throws {
        let incident = AppServices.shared.incident
        for link in DeepLink.allCases { DeepLinkInbox.shared.open(link) }
        _ = try await OpenBeaconSosIntent().perform()
        try await Task.sleep(nanoseconds: 800_000_000)
        XCTAssertEqual(incident.state.phase, .inactive)
        XCTAssertNil(incident.state.input)
        XCTAssertNil(incident.compose)
    }

    private func sos(_ messages: MessagesPath, link: LinkPath = .upToDate, sent: Bool = true, test: Bool = false) -> SosActivityAttributes.ContentState? {
        SosActivityWording.content(phase: .sosActive, alertSent: sent, testMode: test, names: ["Mom", "Dad"], messages: messages, link: link)
    }

    func testNoSosMeansNoActivity() {
        for phase in [IncidentPhase.inactive, .safetyCheckRequested, .resolved] {
            XCTAssertNil(SosActivityWording.content(phase: phase, alertSent: true, testMode: false, names: ["Mom"], messages: .sent, link: .upToDate))
        }
    }

    func testSentIsOnlySaidAfterShePressedSend() {
        XCTAssertEqual(sos(.sent)?.status, "Sent to Mom and Dad")
        XCTAssertEqual(sos(.notOpened, sent: false)?.status, "Nothing sent yet")
        XCTAssertEqual(sos(.composing)?.status, "Press send in Messages")
        XCTAssertEqual(sos(.cancelled)?.status, "Not sent yet")
        XCTAssertEqual(sos(.sent)?.note, "Location updates go out only while Beacon is open.")
    }

    func testTestModeSaysSo() {
        XCTAssertEqual(sos(.notOpened, sent: false, test: true)?.status, "Test mode: nothing was sent")
        XCTAssertEqual(sos(.testMode, link: .off, test: true)?.status, "Test mode: nothing was sent")
        // With Firebase on, the live link is saved even in test mode, so only the text wasn't sent.
        XCTAssertEqual(sos(.testMode, link: .upToDate, test: true)?.status, "Test mode: no text was sent")
    }

    func testNoPromisesAnywhere() {
        for messages in [MessagesPath.notOpened, .composing, .sent, .cancelled, .failed, .testMode, .unavailable] {
            for path in [LinkPath.off, .upToDate, .savedOnPhone, .waitingForFirstConnection, .failed] {
                for (sent, test) in [(true, false), (false, false), (true, true), (false, true)] {
                    let c = sos(messages, link: path, sent: sent, test: test)!
                    let all = "\(c.title) \(c.status) \(c.note)".lowercased()
                    for promise in ["help is", "on the way", "can see you", "know", "up to date"] { XCTAssertFalse(all.contains(promise), all) }
                }
            }
        }
    }

    func testWalkWords() {
        let walking = WalkActivityWording.content(to: "Hostel Lapa", minutes: 12, metres: 850, arriveText: "11:52 PM", arrived: false)
        XCTAssertEqual(walking, .init(title: "To Hostel Lapa", detail: "12 min · 850 m · about 11:52 PM", arrived: false))
        let there = WalkActivityWording.content(to: "Hostel Lapa", minutes: 12, metres: 850, arriveText: "11:52 PM", arrived: true)
        XCTAssertEqual(there.title, "You're at Hostel Lapa")
        XCTAssertFalse("\(walking) \(there)".lowercased().contains("safe"))
    }

    func testArrivedNeedsAGoodNewReadingAtThePlace() {
        let place = GeoPoint(lat: -22.9133, lng: -43.1795)
        func at(_ point: GeoPoint, time: Millis = 200, accuracy: Double? = 10) -> Bool {
            WalkActivityWording.hasArrived(fix: LocationFix(point: point, takenAtMillis: time, accuracyMeters: accuracy), at: place, since: 100)
        }
        XCTAssertTrue(at(place))
        XCTAssertFalse(at(GeoPoint(lat: -22.9143, lng: -43.1795)))    // about 110 m away
        XCTAssertFalse(at(place, time: 50))                           // read before the walk
        XCTAssertFalse(at(place, accuracy: 300)); XCTAssertFalse(at(place, accuracy: nil))
        XCTAssertFalse(WalkActivityWording.hasArrived(fix: nil, at: place, since: 100))
    }
}
