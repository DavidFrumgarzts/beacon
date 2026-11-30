import XCTest
@testable import Beacon

// "AI in Beacon" and city scams: the mode map matches the web, the log keeps no text and at most 20
// answers, and the scam research is read, merged and timed like web/js/cityscams.js.
final class AiInBeaconTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "AiInBeaconTests")
        defaults.removePersistentDomain(forName: "AiInBeaconTests")
        AiLog.defaults = defaults
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: "AiInBeaconTests")
        AiLog.defaults = .standard
    }

    func testModesMatchTheWebFeatureMap() throws {
        let web = String(decoding: try Repo.data("web/js/ai.js"), as: UTF8.self)
        for feature in AiFeatures.all where !AiFeatures.iPhoneOnly.contains(feature) && feature.key != "scan" {
            let mode = switch feature.mode { case .preferOnDevice: "PREFER_ON_DEVICE"; case .onlyOnDevice: "ONLY_ON_DEVICE"; case .onlyInCloud: "ONLY_IN_CLOUD" }
            XCTAssertTrue(web.contains("\(feature.key): { name: \"\(feature.name)\", mode: \(mode), why: \"\(feature.why)\" }"), feature.key)
        }
        XCTAssertEqual(AiFeatures.mode("unknown"), .onlyOnDevice) // the safe side
        XCTAssertEqual(AiFeatures.cityScams.mode.rawValue, "only_in_cloud")
        XCTAssertEqual(AiFeatures.scan.mode, .onlyInCloud) // iOS can't check a photo on the device, so it differs from the web
    }

    func testLogKeepsTheNewestTwentyAndNoText() throws {
        for i in 0..<25 { AiLog.record(feature: i == 24 ? "sos" : "ask", source: i % 2 == 0 ? "on_device" : nil, mode: "prefer_on_device") }
        let entries = AiLog.entries
        XCTAssertEqual(entries.count, 20)
        XCTAssertEqual(entries.first?.feature, "sos")
        let stored = try XCTUnwrap(defaults.data(forKey: "beacon.ailog"))
        let fields = try XCTUnwrap((try JSONSerialization.jsonObject(with: stored) as? [[String: Any]])?.first).keys
        XCTAssertEqual(Set(fields), ["feature", "source", "mode", "at"])
    }

    func testSosWriterRecordsWhereTheSentenceCameFrom() async {
        let profile = UserProfile(name: "Noa")
        _ = await SosMessageWriter(ask: { _ in AiAnswer(text: "Noa is being followed.", ranOnDevice: true) }).write(profile: profile, note: "followed")
        _ = await SosMessageWriter(ask: { _ in throw AiTimeout() }).write(profile: profile, note: "followed")
        XCTAssertEqual(AiLog.entries.map(\.source), [nil, "on_device"])
        XCTAssertEqual(AiLog.entries.map(\.feature), ["sos", "sos"])
    }

    func testWhenWords() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_796_000_000) // Nov 30 2026, 00:53 UTC
        XCTAssertEqual(AiLogWording.when(now.addingTimeInterval(-60), now: now, calendar: cal), "Today, 12:52 AM")
        XCTAssertEqual(AiLogWording.when(now.addingTimeInterval(-6 * 3600), now: now, calendar: cal), "Yesterday, 6:53 PM")
        XCTAssertEqual(AiLogWording.when(now.addingTimeInterval(-3 * 86400), now: now, calendar: cal), "Nov 27, 12:53 AM")
    }

    // ---------- city scams ----------

    private let answer = """
    Here you go:
    ```json
    [{"id":"Fake Police!","title":"Fake police","kind":"Other","level":"avoid","looksLike":["badge flashed fast"],"where":"Centro","whatHappens":"They ask for your wallet.","travelersSay":"made up","whatToDo":"Ask to go to the station.","sources":["https://example.com/x"]},
     {"title":"No look","whatToDo":"x","looksLike":[]},
     {"title":"No advice","looksLike":["x"]},
     {"id":"fake-police","title":"Duplicate","whatToDo":"x","looksLike":["x"]},
     {"title":"Odd kind","kind":"Bus","level":"weird","looksLike":["x"],"whatToDo":"Be careful."}]
    ```
    """

    func testReadResearchFromMemoryDropsLinksAndQuotes() {
        let list = CityScams.readResearch(answer, fromMemory: true)
        XCTAssertEqual(list.map(\.id), ["fake-police", "odd-kind"])
        XCTAssertEqual(list[0].level, "Avoid")
        XCTAssertEqual(list[0].sources, [])
        XCTAssertEqual(list[0].travelersSay, "")
        XCTAssertTrue(list[0].fromMemory)
        XCTAssertEqual(list[1].kind, "Other")
        XCTAssertEqual(list[1].level, "Careful")
    }

    func testReadResearchFromSearchNeedsASource() {
        XCTAssertEqual(CityScams.readResearch(answer).map(\.id), ["fake-police"])
        XCTAssertEqual(CityScams.readResearch("no list here"), [])
        XCTAssertEqual(CityScams.readResearch(nil), [])
    }

    func testResearchRunsOnceADayOnlineAndNotRightAfterATry() {
        let now: Double = 10 * CityScams.day
        XCTAssertFalse(CityScams.needsResearch(nil, now: now, online: false))
        XCTAssertTrue(CityScams.needsResearch(nil, now: now, online: true))
        let fresh = SavedScams(savedAt: now - 1000, scams: [Scam(id: "a", title: "A")])
        XCTAssertFalse(CityScams.needsResearch(fresh, now: now, online: true))
        XCTAssertTrue(CityScams.needsResearch(SavedScams(savedAt: now - 2 * CityScams.day, scams: fresh.scams), now: now, online: true))
        XCTAssertFalse(CityScams.needsResearch(SavedScams(savedAt: 0, scams: [], triedAt: now - 60_000), now: now, online: true))
    }

    func testMergeKeepsTheFirstListAndDropsSameTitles() {
        let merged = CityScams.merge([Scam(id: "a", title: "Street money changers")], [Scam(id: "b", title: "street MONEY changers"), Scam(id: "a", title: "x"), Scam(id: "c", title: "C")])
        XCTAssertEqual(merged.map(\.id), ["a", "c"])
    }

    func testOriginAndStatusWords() {
        XCTAssertEqual(CityScams.origin(Scam(id: "a", title: "A", fromMemory: true), city: "Rio de Janeiro"), "From what AI knows about Rio de Janeiro. Not checked against reports.")
        XCTAssertEqual(CityScams.origin(Scam(id: "a", title: "A", reports: 3), city: "Rio de Janeiro"), "From reports saved for Rio de Janeiro · 3 reports")
        XCTAssertEqual(CityScams.status(city: "Rio", researching: true, savedAt: 0, fromMemory: false), "Looking up the latest reports for Rio…")
        XCTAssertEqual(CityScams.status(city: "Rio", researching: false, savedAt: 0, fromMemory: false), "Saved on this phone. Works with no signal.")
        let nov29 = Date(timeIntervalSince1970: 1_795_960_000).timeIntervalSince1970 * 1000 // Nov 29 2026, UTC
        XCTAssertEqual(CityScams.status(city: "Rio", researching: false, savedAt: nov29, fromMemory: true, timeZone: TimeZone(identifier: "UTC")!), "Some added Nov 29 from what AI knows, not checked. Works with no signal.")
    }

    func testCityNamesAreCleaned() {
        XCTAssertEqual(CityScams.cleanCity("Município do Rio de Janeiro"), "Rio de Janeiro")
        XCTAssertEqual(CityScams.cleanCity("Jaipur Municipal Corporation"), "Jaipur")
    }

    func testThePackScamsDecodeWithIdsAndSigns() throws {
        let pack = try JSONSerialization.jsonObject(with: Repo.data("shared/fixtures/rio-lapa-pack.json")) as? [String: Any]
        let data = try JSONSerialization.data(withJSONObject: pack?["scams"] ?? [])
        let scams = try JSONDecoder().decode([Scam].self, from: data)
        XCTAssertEqual(scams.count, 4)
        XCTAssertEqual(scams.first?.id, "unofficial-airport-taxis")
        XCTAssertFalse(scams.first?.looksLike.isEmpty ?? true)
        XCTAssertFalse(scams.contains { $0.fromMemory })
    }

    @MainActor
    func testStoreResearchesOnceAndSavesForOffline() async {
        let store = CityScamStore(defaults: defaults)
        store.online = { true }
        store.ask = { _ in AiAnswer(text: #"[{"title":"Fake police","looksLike":["badge"],"whatToDo":"Ask to go to the station.","level":"Avoid"}]"#, ranOnDevice: false) }
        let pack = PackStore.bundled()
        await store.refresh(here: nil, pack: pack)
        XCTAssertEqual(store.city, pack.city)
        XCTAssertTrue(store.scams.contains { $0.id == "fake-police" && $0.fromMemory })
        XCTAssertTrue(store.scams.contains { $0.id == "unofficial-airport-taxis" }) // the pack's own come too
        XCTAssertEqual(AiLog.entries.first?.feature, "cityScams")
        XCTAssertEqual(AiLog.entries.first?.source, "in_cloud")
        XCTAssertEqual(AiLog.entries.first?.mode, "only_in_cloud")
        XCTAssertEqual(AiLogWording.onDevice(.simulator, cloudReady: false), "This build can't use Apple's on-device model in the simulator.")

        // Offline, a new store still has the list.
        let offline = CityScamStore(defaults: defaults)
        offline.online = { false }
        await offline.refresh(here: nil, pack: pack)
        XCTAssertTrue(offline.scams.contains { $0.id == "fake-police" })
    }

    @MainActor
    func testNoScamAnswerIsNotLogged() async {
        let store = CityScamStore(defaults: defaults)
        store.online = { true }
        store.ask = { _ in throw FirebaseOff() }
        await store.refresh(here: nil, pack: PackStore.bundled())
        XCTAssertTrue(AiLog.entries.isEmpty)
    }
}
