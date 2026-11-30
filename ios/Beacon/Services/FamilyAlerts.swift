import FirebaseFunctions
import Foundation

// Alerts her trusted people BY ITSELF (no tap): SOS, walked into an area marked dangerous, stopped on the way
// back. Sent as free push notifications by the alertFamily Cloud Function (backend/functions/index.js) to the
// people who opened her family link and turned on "Get alerts on this phone". iOS twin of web/live/js/notify.js.
// With no signal the alert waits on this phone and goes as soon as there's a connection (checked every minute
// and when the connection comes back). She sees every alert that went out.
// Test mode (debug builds): nothing is sent; the log says "Test mode: not sent".
@MainActor
final class FamilyAlerts: ObservableObject {
    enum Kind: String, Codable, Sendable {
        case sos, danger, still
        // What the log says (web WHAT).
        var what: String {
            switch self { case .sos: "SOS"; case .danger: "Walked into an area marked dangerous"; case .still: "Hasn't moved for 5 minutes" }
        }
    }

    // The fields backend/functions/texts.js reads. nil fields are left out.
    struct Fields: Codable, Equatable, Sendable {
        var name = ""
        var message: String?
        var place: String?
        var lat: Double?
        var lng: Double?
        var police: String?
        var minutes: Int?

        var dictionary: [String: Any] {
            var d: [String: Any] = ["name": name]
            if let message { d["message"] = message }
            if let place { d["place"] = place }
            if let lat { d["lat"] = lat }
            if let lng { d["lng"] = lng }
            if let police { d["police"] = police }
            if let minutes { d["minutes"] = minutes }
            return d
        }
    }

    struct Item: Codable, Equatable, Identifiable, Sendable {
        var id = UUID().uuidString
        var kind: Kind
        var at: Millis
        var tripId: String
        var fields: Fields
    }

    struct Sent: Codable, Equatable, Identifiable, Sendable {
        var what: String
        var kind: Kind
        var at: Millis
        var status: String
        var count: Int
        var sentAt: Millis
        var id: String { "\(sentAt)-\(what)" }
    }

    enum Outcome: Equatable { case sent(Int), waiting, nobody }

    @Published private(set) var log: [Sent] = []
    @Published private(set) var queue: [Item] = []

    // Set by AppServices.
    var sync: IncidentSync?
    var hasContacts: () -> Bool = { false }
    var paused: () -> Bool = { false }
    var isOnline: () -> Bool = { true }
    var testMode = TestMode.isOn
    var send: ((Item) async throws -> Int)?      // nil = the alertFamily Cloud Function

    private enum Keys { static let queue = "beacon.alertQueue", log = "beacon.alertLog" }
    private let defaults: UserDefaults
    private var flushing = false
    private var ticker: Task<Void, Never>?
    // Danger and stopped: in memory while Beacon is open, as on the web.
    private var insideZones: Set<String> = []
    private var lastDangerAlert: [String: Millis] = [:]
    private var stillAlerted = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        queue = read(Keys.queue) ?? []
        // Entries from an earlier test-mode run aren't shown once test mode is off.
        log = (read(Keys.log) ?? []).filter { TestMode.isOn || !$0.status.hasPrefix("Test mode") }
    }

    func start() {
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                if let self, !self.queue.isEmpty { await self.flush() }
                try? await Task.sleep(nanoseconds: 60_000_000_000)
            }
        }
    }

    // ---- Triggers ----
    // Every location fix while Beacon is open: walked into an area marked dangerous (once per area an hour),
    // or stopped for 5+ minutes on the way back (once per stop).
    func onLocation(_ fix: LocationFix, pack: SafetyPack, trail: [TrailPoint], wayBack: FamilyAlertRules.WayBack?) {
        guard hasContacts() else { return }
        let now = Clock.nowMillis
        let d = FamilyAlertRules.dangerAlerts(at: fix.point, zones: pack.zones, hour: Clock.hour, wasInside: insideZones, lastAlerted: &lastDangerAlert, now: now)
        insideZones = d.inside
        for zone in d.alert {
            Task { await alert(.danger, Fields(place: zone.name, lat: fix.point.lat, lng: fix.point.lng, police: pack.police)) }
        }
        let minutes = FamilyAlertRules.stoppedMinutes(trail, now: now)
        if minutes < 5 { stillAlerted = false }
        else if FamilyAlertRules.shouldAlertStill(trip: wayBack, at: fix.point, minutes: minutes, now: now, alertedThisStop: stillAlerted) {
            stillAlerted = true
            Task { await alert(.still, Fields(lat: fix.point.lat, lng: fix.point.lng, police: pack.police, minutes: minutes)) }
        }
    }

    // Danger and stopped respect "Pause"; an SOS always goes. Danger and stopped need a family link she sent.
    @discardableResult
    func alert(_ kind: Kind, _ fields: Fields, name: String = "") async -> Outcome {
        guard let sync, hasContacts(), FirebaseSetup.started || testMode else { return .nobody }
        if kind != .sos && (paused() || !sync.tripCreated) { return .nobody }
        var f = fields
        if f.name.isEmpty { f.name = name }
        let item = Item(kind: kind, at: Clock.nowMillis, tripId: sync.tripId, fields: f)
        queue.append(item)
        save()
        await flush()
        if queue.contains(where: { $0.id == item.id }) { return .waiting }
        return .sent(log.first?.count ?? 0)
    }

    // Sends what's waiting. Alerts that can't go yet stay queued.
    func flush() async {
        guard !flushing, !queue.isEmpty, isOnline() else { return }
        flushing = true
        defer { flushing = false }
        if testMode {
            for item in queue { record(item, "Test mode: not sent") }
            queue = []
            save()
            return
        }
        guard let sync, FirebaseSetup.uid != nil else { FirebaseSetup.signIn(); return }
        for item in queue {
            var gone = false
            if Clock.nowMillis - item.at > FamilyAnswers.day {
                record(item, "Not sent: no connection for a day"); gone = true
            } else if item.tripId == sync.tripId && !sync.tripCreated {
                continue // her trip isn't on the server yet (the SOS is still being saved): next time
            } else {
                do {
                    let count = try await (send ?? Self.callAlertFamily)(item)
                    gone = true
                    record(item, count > 0 ? "Sent to \(count)" : "Nobody has alerts on yet", count: count)
                } catch {
                    // Refused for good (bad request, not her trip, daily cap): drop it and say so. Anything else: later.
                    if let code = Self.refusedForGood(error) {
                        gone = true
                        record(item, code == .resourceExhausted ? "Not sent: too many alerts today" : "Not sent")
                    }
                }
            }
            if gone { queue.removeAll { $0.id == item.id }; save() }
        }
    }

    static func refusedForGood(_ error: Error) -> FunctionsErrorCode? {
        let e = error as NSError
        guard e.domain == FunctionsErrorDomain, let code = FunctionsErrorCode(rawValue: e.code) else { return nil }
        return [.invalidArgument, .resourceExhausted, .permissionDenied].contains(code) ? code : nil
    }

    private static func callAlertFamily(_ item: Item) async throws -> Int {
        var data = item.fields.dictionary
        data["kind"] = item.kind.rawValue
        data["tripId"] = item.tripId
        let callable = Functions.functions(region: "us-central1").httpsCallable("alertFamily")
        callable.timeoutInterval = 20
        let result = try await callable.call(data)
        return ((result.data as? [String: Any])?["sent"] as? NSNumber)?.intValue ?? 0
    }

    private func record(_ item: Item, _ status: String, count: Int = 0) {
        log = Array(([Sent(what: item.kind.what, kind: item.kind, at: item.at, status: status, count: count, sentAt: Clock.nowMillis)] + log).prefix(30))
        defaults.set(try? JSONEncoder().encode(log), forKey: Keys.log)
    }

    #if DEBUG
    func showDemo(_ list: [Sent]) { log = list }
    #endif

    private func save() { defaults.set(try? JSONEncoder().encode(queue), forKey: Keys.queue) }

    private func read<T: Decodable>(_ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
