import Combine
import Foundation

// Wires "How is she?" (FamilyAnswering) and the automatic alerts (FamilyAlerts) to the rest of the app:
// her profile, the pack, GPS, the connection, and the SOS. Everything runs only while Beacon is open.
@MainActor
final class FamilyServices {
    let answering = FamilyAnswering()
    let alerts = FamilyAlerts()

    private weak var services: AppServices?
    private var watchSos: AnyCancellable?
    private var alertedSos: String?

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
        // The SOS alert goes out at the moment the SOS is sent (by her, or by itself after a safety check).
        watchSos = s.incident.$view.receive(on: RunLoop.main).sink { [weak self] _ in self?.checkSos() }
    }

    func onLocation(_ fix: LocationFix) {
        answering.onLocation(fix)
        guard let s = services else { return }
        // Researched areas with an official source may alert too (web/js/alerts.js); police data never does.
        var pack = s.help(at: fix.point).pack   // the police number in the alert is the one for where she is
        pack.zones = s.packs.pack.zones + s.city.warningZones
        alerts.onLocation(fix, pack: pack, trail: answering.trail, wayBack: s.city.wayBack) // set by a Safe Walk back to her hotel
    }

    func onNetwork(_ online: Bool) {
        guard online else { return }
        answering.tick()
        Task { await alerts.flush() }
    }

    private func checkSos() {
        guard let s = services else { return }
        let state = s.incident.state
        guard state.phase == .sosActive, state.alertSent, let id = state.input?.sessionId, alertedSos != id else { return }
        alertedSos = id
        let fix = state.lastSentFix ?? state.lastFix
        let fields = FamilyAlerts.Fields(name: s.store.profile.displayName, message: state.message, lat: fix?.point.lat, lng: fix?.point.lng)
        Task { await alerts.alert(.sos, fields) }
    }

    // A new link (or "turn off"): answering follows the new trip.
    func linkChanged() { answering.restart() }
}
