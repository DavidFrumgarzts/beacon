import CryptoKit
import XCTest
@testable import Beacon

// "How is she?" answers, saved updates, the locks family pages open, and the automatic alerts.
// Same rules and words as web/js/checkin.js, web/js/alerts.js and web/js/seal.js.
final class FamilyTests: XCTestCase {
    private let now: Millis = 1_800_000_000_000
    private let lapa = GeoPoint(lat: -22.9133, lng: -43.1801)

    // ---- Wording ----
    func testAnswerTextWithEveryFact() {
        let f = AnswerFacts(name: "Noa", near: "Rua do Lavradio, Rio de Janeiro", minutesAgo: 3, walkedKm: 1.4,
                            plan: .init(place: "Bar Brasil", minutesLeft: 12, home: "her hotel"), inDanger: false)
        XCTAssertEqual(FamilyAnswers.answerText(f), "Noa was near Rua do Lavradio, Rio de Janeiro 3 min ago. She walked 1.4 km in the last hour. She's on her way back from Bar Brasil, about 12 min from her hotel. Not in a dangerous area.")
    }

    func testAnswerTextJustNowAndHoursAndDanger() {
        XCTAssertEqual(FamilyAnswers.answerText(AnswerFacts(name: "Noa", near: "Lapa", minutesAgo: 1, inDanger: true)), "Noa was near Lapa just now. In an area to avoid at night.")
        XCTAssertEqual(FamilyAnswers.answerText(AnswerFacts(name: "Noa", near: "Lapa", minutesAgo: 150, walkedKm: 2)), "Noa was near Lapa 3 h ago. She walked 2 km in the last hour. Not in a dangerous area.")
        XCTAssertEqual(FamilyAnswers.answerText(AnswerFacts(name: "She", near: nil, minutesAgo: nil)), "Beacon doesn't know where She is right now. Her phone has no recent location.")
    }

    func testPromptOnlyCarriesTheFacts() {
        let p = FamilyAnswers.answerPrompt(AnswerFacts(name: "Noa", near: "Lapa", minutesAgo: 5))
        XCTAssertTrue(p.hasPrefix("Write one short, calm message (max 40 words) for Noa's family"))
        XCTAssertTrue(p.hasSuffix("FACTS\nNoa was near Lapa 5 min ago. Not in a dangerous area."))
    }

    // ---- Who gets an answer ----
    func testDecide() {
        XCTAssertEqual(FamilyAnswers.decide(askedAtMillis: now - 3_600_001, viewerUid: "a", now: now, lastByViewer: [:]), .tooOld)
        XCTAssertEqual(FamilyAnswers.decide(askedAtMillis: now, viewerUid: "a", now: now, lastByViewer: ["a": now - 60_000]), .tooOften)
        XCTAssertEqual(FamilyAnswers.decide(askedAtMillis: now, viewerUid: "a", now: now, lastByViewer: ["a": now - 300_000, "b": now]), .answer)
        XCTAssertEqual(FamilyAnswers.refusal(.answer, paused: true, name: "Noa"), "Noa has paused check-ins for now.")
        XCTAssertEqual(FamilyAnswers.refusal(.tooOften, paused: false, name: "Noa"), "You asked a few minutes ago. Beacon answers with a new location every 5 minutes.")
        XCTAssertNil(FamilyAnswers.refusal(.answer, paused: false, name: "Noa"))
    }

    // ---- Trail and saved updates ----
    func testTrailKeepsAPointEvery2MinutesOr30Metres() {
        let first = FamilyAnswers.record(lapa, into: [], now: now)!
        XCTAssertNil(FamilyAnswers.record(GeoPoint(lat: lapa.lat + 0.0001, lng: lapa.lng), into: first, now: now + 60_000)) // 11 m, 1 min
        XCTAssertEqual(FamilyAnswers.record(GeoPoint(lat: lapa.lat + 0.0005, lng: lapa.lng), into: first, now: now + 60_000)?.count, 2) // 55 m
        XCTAssertEqual(FamilyAnswers.record(lapa, into: first, now: now + 120_000)?.count, 2)
        let old = [TrailPoint(lat: 0, lng: 0, t: now - FamilyAnswers.day - 1)]
        XCTAssertEqual(FamilyAnswers.record(lapa, into: old, now: now)?.count, 1) // older than a day is dropped
    }

    func testWalkedKm() {
        let t = [TrailPoint(lat: -22.9, lng: -43.18, t: now - 50 * 60_000), TrailPoint(lat: -22.91, lng: -43.18, t: now - 10 * 60_000)]
        XCTAssertEqual(FamilyAnswers.walkedKm(t, now: now), 1.1)
        XCTAssertEqual(FamilyAnswers.walkedKm([TrailPoint(lat: -22.9, lng: -43.18, t: now - 60_000), TrailPoint(lat: -22.901, lng: -43.18, t: now)], now: now), 0) // 111 m
    }

    func testSavedUpdateThinsTheTrailAndDropsJustNow() {
        let points = (0..<250).map { TrailPoint(lat: -22.9 + Double($0) * 0.000011, lng: -43.123456789, t: now - 3_000_000 + Millis($0) * 10_000) }
        let facts = AnswerFacts(name: "Noa", near: "Lapa", minutesAgo: 4, at: points.last)
        let u = FamilyAnswers.savedUpdate(facts, trail: points, now: now)
        XCTAssertEqual(u.text, "Noa was near Lapa. Not in a dangerous area.")
        XCTAssertLessThanOrEqual(u.trail.count, 101)
        XCTAssertEqual(u.trail.last?.t, points.last?.t)
        XCTAssertEqual(u.at?.lng, -43.12346)
        XCTAssertLessThan(Seal.json(u.json).count, 15_000)
    }

    func testShouldSave() {
        XCTAssertTrue(FamilyAnswers.shouldSave(now: now, lastSavedAt: now - 300_000, lastPointAt: nil))
        XCTAssertTrue(FamilyAnswers.shouldSave(now: now, lastSavedAt: now - 120_000, lastPointAt: now - 1000))
        XCTAssertFalse(FamilyAnswers.shouldSave(now: now, lastSavedAt: now - 120_000, lastPointAt: now - 200_000))
        XCTAssertFalse(FamilyAnswers.shouldSave(now: now, lastSavedAt: now - 60_000, lastPointAt: now))
    }

    // ---- Locks ----
    func testSealOpensOnlyForTheAsker() throws {
        let asker = P256.KeyAgreement.PrivateKey()
        let jwkText = Seal.json(Seal.jwk(asker.publicKey))
        let sealed = try Seal.seal(to: try Seal.publicKey(jwkText: jwkText), "{\"text\":\"Noa is OK\"}")
        XCTAssertEqual(try Seal.unseal(asker, sealed), "{\"text\":\"Noa is OK\"}")
        XCTAssertThrowsError(try Seal.unseal(P256.KeyAgreement.PrivateKey(), sealed))
        XCTAssertEqual(Seal.unb64(sealed["iv"] as! String)?.count, 12)
        let epk = sealed["epk"] as! [String: Any]
        XCTAssertEqual(epk["kty"] as? String, "EC"); XCTAssertEqual(epk["crv"] as? String, "P-256")
        XCTAssertThrowsError(try Seal.publicKey(jwkText: "{\"kty\":\"RSA\"}"))
    }

    func testLinkKeyLock() throws {
        let key = Seal.makeLinkKey()
        XCTAssertEqual(key.count, 43)
        XCTAssertNil(key.firstIndex { "+/=".contains($0) })
        let lock = try Seal.lock(with: key, "saved")
        XCTAssertEqual(try Seal.open(with: key, lock), "saved")
        XCTAssertThrowsError(try Seal.open(with: Seal.makeLinkKey(), lock))
    }

    // A JWK made by a browser (WebCrypto) opens what CryptoKit locked: fixed vector from Chrome's exportKey.
    func testBrowserJwkImports() throws {
        let browser = P256.KeyAgreement.PrivateKey()
        let jwk = Seal.jwk(private: browser)
        let key = try Seal.publicKey(jwk: jwk)
        XCTAssertEqual(key.x963Representation, browser.publicKey.x963Representation)
    }

    // ---- Alerts ----
    private func zone(_ name: String, from: Int = 0, to: Int = 24, level: ZoneLevel = .avoid) -> SafetyZone {
        SafetyZone(name: name, level: level, polygon: [[-22.92, -43.19], [-22.92, -43.17], [-22.90, -43.17], [-22.90, -43.19]], riskyFromHour: from, riskyToHour: to, reasons: [])
    }

    func testDangerAlertsOncePerAreaAnHour() {
        var last: [String: Millis] = [:]
        let zones = [zone("Lapa arches"), zone("Careful street", level: .careful), zone("Night only", from: 23, to: 5)]
        let a = FamilyAlertRules.dangerAlerts(at: lapa, zones: zones, hour: 14, wasInside: [], lastAlerted: &last, now: now)
        XCTAssertEqual(a.alert.map(\.name), ["Lapa arches"])
        let b = FamilyAlertRules.dangerAlerts(at: lapa, zones: zones, hour: 14, wasInside: a.inside, lastAlerted: &last, now: now + 60_000)
        XCTAssertTrue(b.alert.isEmpty) // still inside
        let c = FamilyAlertRules.dangerAlerts(at: lapa, zones: zones, hour: 14, wasInside: [], lastAlerted: &last, now: now + 30 * 60_000)
        XCTAssertTrue(c.alert.isEmpty) // left and came back within the hour
        let d = FamilyAlertRules.dangerAlerts(at: lapa, zones: zones, hour: 23, wasInside: [], lastAlerted: &last, now: now + 61 * 60_000)
        XCTAssertEqual(Set(d.alert.map(\.name)), ["Lapa arches", "Night only"])
    }

    func testStoppedMinutes() {
        let still = (0...7).map { TrailPoint(lat: lapa.lat, lng: lapa.lng, t: now - Millis(7 - $0) * 60_000) }
        XCTAssertEqual(FamilyAlertRules.stoppedMinutes(still, now: now), 7)
        XCTAssertEqual(FamilyAlertRules.stoppedMinutes(still, now: now + 5 * 60_000), 0) // GPS stopped
        let moved = [TrailPoint(lat: -22.95, lng: -43.18, t: now - 9 * 60_000)] + still.suffix(3)
        XCTAssertEqual(FamilyAlertRules.stoppedMinutes(moved, now: now), 2)
    }

    func testStillOnlyOnTheWayBack() {
        let trip = FamilyAlertRules.WayBack(place: GeoPoint(lat: -22.95, lng: -43.18), home: GeoPoint(lat: -22.97, lng: -43.18), savedAt: now - 3_600_000)
        XCTAssertTrue(FamilyAlertRules.shouldAlertStill(trip: trip, at: lapa, minutes: 6, now: now, alertedThisStop: false))
        XCTAssertFalse(FamilyAlertRules.shouldAlertStill(trip: trip, at: lapa, minutes: 4, now: now, alertedThisStop: false))
        XCTAssertFalse(FamilyAlertRules.shouldAlertStill(trip: trip, at: lapa, minutes: 6, now: now, alertedThisStop: true))
        XCTAssertFalse(FamilyAlertRules.shouldAlertStill(trip: trip, at: trip.home, minutes: 6, now: now, alertedThisStop: false))
        XCTAssertFalse(FamilyAlertRules.shouldAlertStill(trip: nil, at: lapa, minutes: 6, now: now, alertedThisStop: false))
    }

    @MainActor
    func testAlertQueueInTestModeLogsWithoutSending() async {
        let defaults = UserDefaults(suiteName: "FamilyTests")!
        defaults.removePersistentDomain(forName: "FamilyTests")
        let alerts = FamilyAlerts(defaults: defaults)
        alerts.sync = IncidentSync()
        alerts.hasContacts = { true }
        alerts.testMode = true
        var called = 0
        alerts.send = { _ in called += 1; return 2 }
        let outcome = await alerts.alert(.sos, .init(name: "Noa", message: "Help"))
        XCTAssertEqual(outcome, .sent(0))
        XCTAssertEqual(called, 0)
        XCTAssertEqual(alerts.log.first?.status, "Test mode: not sent")
        XCTAssertEqual(alerts.log.first?.what, "SOS")
        XCTAssertTrue(alerts.queue.isEmpty)
    }

    func testAiLogKeepsTwentyNewestFirstWithoutText() {
        UserDefaults.standard.removeObject(forKey: AiLog.key)
        for i in 0..<25 { AiLog.record(feature: "f\(i)", source: i % 2 == 0 ? "on_device" : nil, mode: "only_on_device") }
        XCTAssertEqual(AiLog.entries.count, 20)
        XCTAssertEqual(AiLog.entries.first?.feature, "f24")
        UserDefaults.standard.removeObject(forKey: AiLog.key)
    }
}
