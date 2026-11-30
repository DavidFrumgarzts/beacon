import Foundation
import Network

// Answers one question: does the phone have a working connection right now?
// Used to say honestly whether live updates can leave the phone, and to count points while they can't.
// It is a hint, never a reason to refuse a route: routes try the network and the saved streets themselves.
@MainActor
final class NetworkMonitor: ObservableObject {
    @Published private(set) var isOnline = true
    var onChange: ((Bool) -> Void)?

    private var monitor: NWPathMonitor?
    private var recheck: Task<Void, Never>?

    func start() {
        watch()
        guard recheck == nil else { return }
        // A monitor can miss the connection coming back and say "offline" for good. A new one reads the real state,
        // so while this says offline, a new one is started every 15 seconds.
        recheck = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                if let self, !self.isOnline { self.watch() }
            }
        }
    }

    private func watch() {
        monitor?.cancel()
        let new = NWPathMonitor()
        monitor = new
        new.pathUpdateHandler = { [weak self, weak new] path in
            let online = path.status == .satisfied
            Task { @MainActor in
                guard let self, let new, self.monitor === new, self.isOnline != online else { return }
                self.isOnline = online
                self.onChange?(online)
            }
        }
        new.start(queue: DispatchQueue(label: "beacon.network"))
    }
}
