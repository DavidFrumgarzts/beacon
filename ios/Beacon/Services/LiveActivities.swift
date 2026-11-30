@preconcurrency import ActivityKit
import Combine
import UIKit

// Shows the SOS and the safe walk on the Lock Screen and in the Dynamic Island. It only watches them and copies
// their real state; it can't start, send or end either. No push: the app updates it itself, so it can only change
// while Beacon is running. Words: Logic/ActivityWording.swift. Views: BeaconWidgets/.
@MainActor
final class LiveActivities {
    private let sos = ActivitySlot<SosActivityAttributes>()
    private let walk = ActivitySlot<WalkActivityAttributes>()
    private var walking: (id: String, startedAt: Millis, arrived: Bool)?
    private var watching: Set<AnyCancellable> = []

    func start(_ services: AppServices) {
        // No SOS or walk survives a restart of the app, so anything from before is stale. Checked again each time Beacon
        // comes back on screen, because iOS may list old activities a moment after launch.
        sos.endLeftovers(); walk.endLeftovers()
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.sos.endLeftovers(); self?.walk.endLeftovers() } }
            .store(in: &watching)

        let incident = services.incident
        incident.$view.combineLatest(incident.$messages, services.sync.$link, services.store.$contacts)
            .sink { [weak self, weak incident] view, messages, link, contacts in
                guard let self, let incident else { return }
                let content = SosActivityWording.content(phase: view.phase, alertSent: view.alertSent, testMode: view.testMode,
                                                         names: contacts.map(\.name), messages: messages, link: link)
                // The engine sets `state` before it publishes `view`, so this is the same SOS.
                guard let content, let startedAt = incident.state.input?.startedAtMillis else { self.sos.end(); return }
                self.sos.show(content, id: "\(startedAt)", staleAt: Date().addingTimeInterval(Self.sosStale), importance: 100) { SosActivityAttributes(startedAt: Date(millis: startedAt)) }
            }
            .store(in: &watching)

        services.city.$walk.combineLatest(services.location.$lastFix)
            .sink { [weak self] walk, fix in self?.show(walk, fix: fix) }
            .store(in: &watching)

        // Going to the background: from now on nothing can update it, so the "not updated" clock starts here.
        NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.sos.refresh(staleAt: Date().addingTimeInterval(Self.sosStale)) } }
            .store(in: &watching)
    }

    // Ends when the walk ends. "Arrived" needs a good GPS reading at the place, so it can only change while
    // Beacon is open. The activity goes stale when the planned time is up, and then says only that.
    private func show(_ now: CityService.Walk?, fix: LocationFix?) {
        guard let now else { walking = nil; walk.end(); return }
        let id = "\(now.to.id)|\(now.metres)"      // the same walk when only its note changes
        if walking?.id != id { walking = (id, Clock.nowMillis, false) }
        guard var current = walking else { return }
        if WalkActivityWording.hasArrived(fix: fix, at: now.to.point, since: current.startedAt) { current.arrived = true; walking = current }
        let arrival = current.startedAt + Millis(now.minutes) * 60_000
        let content = WalkActivityWording.content(to: now.to.name, minutes: now.minutes, metres: now.metres, arriveText: Clock.timeText(arrival), arrived: current.arrived)
        walk.show(content, id: "\(id)|\(current.startedAt)", staleAt: Date(millis: arrival)) {
            WalkActivityAttributes(startedAt: Date(millis: current.startedAt), plannedArrival: Date(millis: arrival))
        }
    }

    // After this long with no update the activity says so, because iOS may have closed the app.
    static let sosStale: TimeInterval = 15 * 60
}

extension Date {
    init(millis: Millis) { self.init(timeIntervalSince1970: Double(millis) / 1000) }
}

// One activity of one kind. Changes run one after the other, so a late update can't land after the end.
@MainActor
final class ActivitySlot<Attributes: ActivityAttributes & Sendable> where Attributes.ContentState: Sendable {
    private var activityId: String?
    private var shownId: String?                    // which SOS or walk it is for
    private var content: Attributes.ContentState?
    private var importance: Double = 0              // which one the Dynamic Island shows first
    private var last: Task<Void, Never>?

    func show(_ new: Attributes.ContentState, id: String, staleAt: Date, importance: Double = 0, attributes: () -> Attributes) {
        if shownId != id { end() }
        if let activityId {
            guard new != content else { return }
            content = new
            self.importance = importance
            update(activityId, new, staleAt)
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            // Fails when Beacon isn't on screen; the next change tries again.
            guard let activity = try? Activity.request(attributes: attributes(), content: ActivityContent(state: new, staleDate: staleAt, relevanceScore: importance)) else { return }
            self.importance = importance
            activityId = activity.id; shownId = id; content = new
        }
    }

    func refresh(staleAt: Date) {
        if let activityId, let content { update(activityId, content, staleAt) }
    }

    func end() {
        guard let id = activityId else { return }
        activityId = nil; shownId = nil; content = nil
        queue { await Self.end([id]) }
    }

    func endLeftovers() {
        let ids = Activity<Attributes>.activities.map(\.id).filter { $0 != activityId }
        if !ids.isEmpty { queue { await Self.end(ids) } }
    }

    private func update(_ id: String, _ state: Attributes.ContentState, _ staleAt: Date) {
        let new = ActivityContent(state: state, staleDate: staleAt, relevanceScore: importance)
        queue { await Self.update(id, new) }
    }

    private func queue(_ work: @escaping @Sendable () async -> Void) {
        last = Task { [last] in await last?.value; await work() }
    }

    nonisolated private static func update(_ id: String, _ new: ActivityContent<Attributes.ContentState>) async {
        for activity in Activity<Attributes>.activities where activity.id == id { await activity.update(new) }
    }

    nonisolated private static func end(_ ids: [String]) async {
        for activity in Activity<Attributes>.activities where ids.contains(activity.id) { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}
