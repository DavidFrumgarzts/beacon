import CoreLocation
@preconcurrency import FirebaseFirestore
import Foundation

// "How is she?": her phone answers her trusted people BY ITSELF while Beacon is open (iOS twin of
// web/live/js/answering.js). The answer is built on this phone from what's saved here (her last position,
// the last hour of her trail, areas to avoid), written by Apple's on-device model when it can (ONLY ON THE
// IPHONE: her location never goes to a cloud model) or in plain words, then locked for the asker only
// (Logic/Seal.swift). She sees every answer that went out and can pause.
// Saved updates: every 5 minutes (2 when she's moving) her latest update is locked with the family link's
// key and saved at trips/{tripId}/latest/now, so her people see it even when her phone can't answer.
// With no signal Firestore keeps the writes on this phone and sends them when signal is back.
@MainActor
final class FamilyAnswering: ObservableObject {
    struct Answer: Codable, Equatable, Identifiable, Sendable {
        var who: String
        var askedAt: Millis
        var answeredAt: Millis
        var text: String
        var source: String?          // "on_device", or nil when the plain words answered
        var id: Millis { answeredAt }
    }

    @Published private(set) var answers: [Answer] = []
    @Published var paused = false { didSet { defaults.set(paused, forKey: Keys.paused) } }

    // Set by AppServices.
    var sync: IncidentSync?
    var profile: () -> UserProfile = { UserProfile() }
    var pack: () -> SafetyPack? = { nil }
    var wayBack: () -> AnswerFacts.Plan? = { nil }   // Safe Walk fills this in when it comes to iOS

    private enum Keys {
        static let log = "beacon.checkinLog", paused = "beacon.checkinPaused", trail = "beacon.trail", lastBy = "beacon.lastAnswerBy"
    }
    private let defaults = UserDefaults.standard
    private var listener: ListenerRegistration?
    private var listeningTrip: String?
    private var handling: Set<String> = []
    private var bad: Set<String> = []            // questions whose key can't be used: never retried
    private var lastSavedAt: Millis = 0
    private var saving = false
    private var ticker: Task<Void, Never>?

    init() {
        answers = read(Keys.log) ?? []
        paused = defaults.bool(forKey: Keys.paused)
    }

    var trail: [TrailPoint] { read(Keys.trail) ?? [] }

    // ---- Lifecycle ----
    func start() {
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
    }

    // Every 30 s while Beacon is open: keep the listener alive, and save her latest update when due.
    func tick() {
        listen()
        Task { await saveLatest() }
    }

    func onLocation(_ fix: LocationFix) {
        if let next = FamilyAnswers.record(fix.point, into: trail, now: Clock.nowMillis) { write(next, Keys.trail) }
    }

    // A new link (new trip) or "turn off": forget the old listener and start again.
    func restart() {
        listener?.remove(); listener = nil; listeningTrip = nil; lastSavedAt = 0
        tick()
    }

    // ---- Answering ----
    private struct Question: Sendable {
        var id: String, viewerUid: String, askerName: String, askerKey: String, askedAtMillis: Millis?
    }

    private func listen() {
        guard let sync, sync.tripCreated, FirebaseSetup.started, FirebaseSetup.uid != nil else { return }
        let tripId = sync.tripId
        guard listener == nil || listeningTrip != tripId else { return }
        listener?.remove()
        listeningTrip = tripId
        let ref = Firestore.firestore().collection("trips").document(tripId).collection("checkins")
        listener = ref.whereField("answer", isEqualTo: NSNull()).addSnapshotListener { [weak self] snapshot, error in
            let questions = (snapshot?.documents ?? []).map { d in
                let q = d.data()
                return Question(id: d.documentID, viewerUid: q["viewerUid"] as? String ?? "", askerName: q["askerName"] as? String ?? "",
                                askerKey: q["askerKey"] as? String ?? "", askedAtMillis: (q["askedAtMillis"] as? NSNumber)?.int64Value)
            }
            let dropped = error != nil
            Task { @MainActor in
                guard let self else { return }
                if dropped { self.listener = nil; self.listeningTrip = nil; return } // offline or refused: the next tick restarts it
                for q in questions where !self.handling.contains(q.id) && !self.bad.contains(q.id) {
                    self.handling.insert(q.id)
                    Task { await self.answer(q, ref: ref.document(q.id)); self.handling.remove(q.id) }
                }
            }
        }
    }

    private func answer(_ q: Question, ref: DocumentReference) async {
        guard let key = try? Seal.publicKey(jwkText: q.askerKey) else { bad.insert(q.id); return }
        let name = herName, now = Clock.nowMillis
        var lastBy: [String: Millis] = read(Keys.lastBy) ?? [:]
        let verdict = FamilyAnswers.decide(askedAtMillis: q.askedAtMillis, viewerUid: q.viewerUid, now: now, lastByViewer: lastBy)
        var text = FamilyAnswers.refusal(verdict, paused: paused, name: name)
        var at: TrailPoint?
        var source: String?
        if text == nil {
            lastBy[q.viewerUid] = now
            write(lastBy, Keys.lastBy)
            let facts = await self.facts()
            at = facts.at
            // Her location: on this phone only. No model on this phone: the plain words.
            if let written = try? await AiModels.askOnlyOnDevice(FamilyAnswers.answerPrompt(facts)), !written.text.isEmpty {
                text = written.text
                source = written.ranOnDevice ? "on_device" : nil
            } else {
                text = FamilyAnswers.answerText(facts)
            }
            AiLog.record(feature: "checkin", source: source, mode: "only_on_device")
        }
        let body = text ?? ""
        let payload: [String: Any] = ["text": body, "at": at.map { ["lat": $0.lat, "lng": $0.lng, "t": $0.t] as [String: Any] } ?? NSNull()]
        guard let sealed = try? Seal.seal(to: key, Seal.json(payload)) else { bad.insert(q.id); return }
        ref.updateData(["answer": sealed, "answeredAtMillis": Clock.nowMillis]) { error in
            let problem = error?.localizedDescription
            Task { @MainActor in if let problem { SyncLog.refused("checkins/\(SyncLog.short(q.id))", problem) } else { SyncLog.accepted("checkins/\(SyncLog.short(q.id)) answered") } }
        }
        let entry = Answer(who: q.askerName.isBlank ? "Someone" : q.askerName, askedAt: q.askedAtMillis ?? now, answeredAt: Clock.nowMillis, text: body, source: source)
        answers = Array(([entry] + answers).prefix(30))
        write(answers, Keys.log)
    }

    // ---- Saved updates ----
    @discardableResult
    func saveLatest(force: Bool = false) async -> Bool {
        guard !saving, let sync, sync.tripCreated, FirebaseSetup.started, FirebaseSetup.uid != nil, !paused, let last = trail.last else { return false }
        let now = Clock.nowMillis
        guard force || FamilyAnswers.shouldSave(now: now, lastSavedAt: lastSavedAt, lastPointAt: last.t) else { return false }
        saving = true
        defer { saving = false }
        let tripId = sync.tripId, key = sync.linkKey
        let update = FamilyAnswers.savedUpdate(await facts(), trail: trail, now: now)
        guard let lock = try? Seal.lock(with: key, Seal.json(update.json)) else { return false }
        lastSavedAt = now
        Firestore.firestore().collection("trips").document(tripId).collection("latest").document("now").setData(["lock": lock, "savedAtMillis": now]) { error in
            let problem = error?.localizedDescription
            Task { @MainActor in if let problem { SyncLog.refused("trips/\(SyncLog.short(tripId))/latest/now", problem) } else { SyncLog.accepted("trips/\(SyncLog.short(tripId))/latest/now") } }
        }
        return true
    }

    // ---- Facts, from this phone ----
    private var herName: String {
        let name = profile().name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "She" : name
    }

    func facts() async -> AnswerFacts {
        let t = trail, now = Clock.nowMillis
        guard let last = t.last else { return AnswerFacts(name: herName, near: nil, minutesAgo: nil) }
        let pack = pack()
        let near = await Self.streetNear(last.point) ?? pack.flatMap { $0.city.isEmpty ? nil : $0.city } ?? "her last saved spot"
        let inDanger = (pack?.zones ?? []).contains { $0.level == .avoid && ZoneChecker.isInside(last.point, polygon: $0.polygon) }
        return AnswerFacts(name: herName, near: near, minutesAgo: Int((Double(now - last.t) / 60_000).rounded()),
                           walkedKm: FamilyAnswers.walkedKm(t, now: now), plan: wayBack(), inDanger: inDanger, at: last)
    }

    // "Rua do Lavradio, Rio de Janeiro", from Apple's geocoder. nil with no signal.
    private static func streetNear(_ p: GeoPoint) async -> String? {
        let placemark = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: p.lat, longitude: p.lng), preferredLocale: Locale(identifier: "en_US")).first
        guard let placemark else { return nil }
        let parts = [placemark.thoroughfare ?? placemark.subLocality, placemark.locality].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    #if DEBUG
    func showDemo(_ list: [Answer]) { answers = list }
    #endif

    // ---- Storage ----
    private func read<T: Decodable>(_ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func write<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
}
