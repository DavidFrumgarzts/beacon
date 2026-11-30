import Combine
import Foundation

// Wires "How is she?" (FamilyAnswering) and the automatic alerts (FamilyAlerts) to the rest of the app:
// her profile, the pack, GPS, the connection, and the SOS. While her people have her link and sharing isn't paused,
// location keeps Beacon running in the background too (not after she force-quits it).
@MainActor
final class FamilyServices {
    let answering = FamilyAnswering()
    let alerts = FamilyAlerts()

    private weak var services: AppServices?
    private var watchSos: AnyCancellable?
    private var watchLog: AnyCancellable?
    private var watchSharing: AnyCancellable?
    private var watchWalk: AnyCancellable?
    private var route: RouteWatch?
    private var lateTicker: Task<Void, Never>?
    private var sharing = false
    private var alertedSos: String?
    private var endedSos: String?

    func start(_ s: AppServices) {
        services = s
        answering.sync = s.sync
        answering.profile = { [weak s] in s?.store.profile ?? UserProfile() }
        answering.pack = { [weak s] in
            guard let s else { return nil }
            var pack = s.help(at: s.location.lastFix?.point).pack   // the city's name is the one she is in
            pack.zones = s.packs.pack.zones                         // always all of them: each is checked against her position
            return pack
        }
        alerts.sync = s.sync
        alerts.hasContacts = { [weak s] in !(s?.store.contacts.isEmpty ?? true) }
        alerts.paused = { [weak self] in self?.answering.paused ?? false }
        alerts.isOnline = { [weak s] in s?.network.isOnline ?? true }
        #if DEBUG
        // -demoFamily YES: made-up answers and alerts, so the Family screen can be seen without Firebase.
        if UserDefaults.standard.bool(forKey: "demoFamily") {
            let now = Clock.nowMillis, min: Millis = 60_000
            answering.showDemo([
                .init(who: "Mom", askedAt: now - 3 * min, answeredAt: now - 3 * min, text: "Noa is near Rua do Lavradio in Lapa, seen 2 minutes ago. She walked 1.4 km in the last hour and is not in a dangerous area.", source: "on_device"),
                .init(who: "Dad", askedAt: now - 90 * min, answeredAt: now - 90 * min, text: "Noa was near Rua Joaquim Silva, Rio de Janeiro just now. She walked 0.6 km in the last hour. Not in a dangerous area.", source: nil),
            ])
            alerts.showDemo([
                .init(what: FamilyAlerts.Kind.danger.what, kind: .danger, at: now - 15 * min, status: "Sent to 2", count: 2, sentAt: now - 15 * min),
                .init(what: FamilyAlerts.Kind.sos.what, kind: .sos, at: now - 160 * min, status: "Test mode: not sent", count: 0, sentAt: now - 160 * min),
            ])
            s.sync.familyLinkSentAt = Date()
        }
        #endif
        answering.start()
        alerts.start()
        // Both publish just before they change, so look on the next turn of the run loop.
        watchSharing = s.sync.objectWillChange.map { _ in () }.merge(with: answering.$paused.map { _ in () })
            .receive(on: RunLoop.main).sink { [weak self] in self?.updateSharing() }
        updateSharing()
        // The walk on the map: is she late? Checked on a clock too, so losing GPS doesn't stop the alert.
        watchWalk = s.city.$walk.receive(on: RunLoop.main).sink { [weak self] walk in self?.walkChanged(walk) }
        lateTicker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                self?.checkLate()
            }
        }
        // The SOS alert goes out at the moment the SOS is sent (by her, or by itself after a safety check).
        watchSos = s.incident.$view.receive(on: RunLoop.main).sink { [weak self] _ in self?.checkSos() }
        // An alert that was waiting has gone (or was refused): the SOS screen says so.
        watchLog = alerts.$log.dropFirst().receive(on: RunLoop.main).sink { [weak self] log in
            guard let incident = self?.services?.incident, let last = log.first else { return }
            if last.kind == .sos, incident.alert == .waiting { incident.alert = .sent(last.count) }
            if last.kind == .ended, incident.endedAlert == .waiting { incident.endedAlert = .sent(last.count) }
        }
    }

    private func updateSharing() {
        guard let s = services else { return }
        let on = s.sync.tripCreated && s.sync.familyLinkSentAt != nil && !answering.paused
        guard on != sharing else { return }
        sharing = on
        if on { s.location.start(for: "family") } else { s.location.stop(for: "family") }
    }

    func onLocation(_ fix: LocationFix) {
        answering.onLocation(fix)
        guard let s = services else { return }
        let police = s.help(at: fix.point).pack.police   // the number for where she is
        let packZones = s.packs.pack.zones.map { zone in var z = zone; z.riskyFromHour = 0; z.riskyToHour = 24; return z }
        let home = (s.city.hotel ?? BookingStore.saved.flatMap { BookingStore.hotel(for: $0) })?.point
        alerts.onLocation(fix, zones: packZones + s.city.alertZones(here: fix.point), police: police, trail: answering.trail, home: home)
        route?.onFix(fix.point, accuracyMeters: fix.accuracyMeters)
        checkLate()
    }

    private func walkChanged(_ walk: CityService.Walk?) {
        guard let s = services, let walk else { route = nil; return }
        let id = "\(walk.to.id)|\(walk.metres)"   // the same walk when only its note changes
        guard route?.id != id else { return }
        route = RouteWatch(id: id, name: walk.to.name, to: walk.to.point, minutes: walk.minutes, startedAt: Clock.nowMillis, from: s.location.lastFix?.point)
    }

    private func checkLate() {
        guard let s = services, let name = route?.name, route?.becameLate(now: Clock.nowMillis) == true else { return }
        let last = s.location.lastFix?.point
        alerts.routeIsLate(to: name, lastSeen: last, police: s.help(at: last).pack.police)
    }

    func onNetwork(_ online: Bool) {
        guard online else { return }
        answering.tick()
        Task { await alerts.flush() }
    }

    private func checkSos() {
        guard let s = services else { return }
        let state = s.incident.state
        // "I'm safe now": the people who got the SOS hear that it's over.
        if state.phase == .resolved, state.alertSent, let id = state.input?.sessionId, alertedSos == id, endedSos != id {
            endedSos = id
            s.incident.endedAlert = .sending
            let name = s.store.profile.displayName
            Task { s.incident.endedAlert = path(await alerts.alert(.ended, FamilyAlerts.Fields(name: name))) }
            return
        }
        guard state.phase == .sosActive, state.alertSent, let id = state.input?.sessionId, alertedSos != id else { return }
        alertedSos = id
        let fix = state.lastSentFix ?? state.lastFix
        let fields = FamilyAlerts.Fields(name: s.store.profile.displayName, message: state.message, lat: fix?.point.lat, lng: fix?.point.lng)
        s.incident.alert = .sending
        Task { s.incident.alert = path(await alerts.alert(.sos, fields)) }
    }

    private func path(_ outcome: FamilyAlerts.Outcome) -> AlertPath {
        if alerts.testMode { return .testMode }
        switch outcome {
        case .sent(let count): return .sent(count)
        case .waiting: return .waiting
        case .offline, .nobody: return .nobody
        }
    }

    // A new link (or "turn off"): answering follows the new trip.
    func linkChanged() { answering.restart(); updateSharing() }
}
