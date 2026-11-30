import Combine
import Foundation

// The beacon:// links. ANY app or website can open one, so a link only ever picks a screen. None of them can
// start, send or end anything: beacon://sos shows Home with "Hold for SOS", and she still has to hold it.
// Widgets, the Control Center button and Siri shortcuts all use these same links. Tested in LiveActivityTests.
enum DeepLink: String, CaseIterable, Sendable {
    case home, sos
    case ask    // Ask Beacon, always empty: a link can't ask a question for her
    case ok     // Home, where she taps "I'm OK" herself

    // Exactly beacon://<name>. Anything after the name is refused for a path and ignored for a query.
    init?(_ url: URL) {
        guard url.scheme?.lowercased() == "beacon", let host = url.host()?.lowercased(), url.path().isEmpty || url.path() == "/" else { return nil }
        self.init(rawValue: host)
    }

    var url: URL { URL(string: "beacon://\(rawValue)")! }
}

// Where a link waits until the app's screen is ready (RootView shows it). It holds only the link.
@MainActor
final class DeepLinkInbox: ObservableObject {
    static let shared = DeepLinkInbox()

    struct Visit: Equatable, Sendable { let id = UUID(); var link: DeepLink }
    @Published private(set) var visit: Visit?

    func open(_ link: DeepLink) { visit = Visit(link: link) }
    func done() { visit = nil }
}
