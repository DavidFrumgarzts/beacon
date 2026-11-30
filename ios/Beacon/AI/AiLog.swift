import Foundation

// "AI in Beacon": the last 20 AI answers on this iPhone, newest first. Only which feature asked, where the
// answer was written and when: no question and no answer text is ever kept. Stays on the phone
// (UserDefaults "beacon.ailog", the same key and fields as the web app's log).
//   feature: a key from AiFeatures ("ask", "sos", "cityScams", ...)
//   source:  "on_device", "in_cloud", or nil when no model answered and the saved rules did
//   mode:    "prefer_on_device", "only_on_device" or "only_in_cloud"
enum AiLog {
    struct Entry: Codable, Equatable, Sendable {
        var feature: String
        var source: String?
        var mode: String
        var at: Date
    }

    static let key = "beacon.ailog"
    static let limit = 20
    // Swappable for tests.
    nonisolated(unsafe) static var defaults: UserDefaults = .standard

    static func record(feature: String, source: String?, mode: String) {
        let entry = Entry(feature: feature, source: source, mode: mode, at: Date())
        let all = [entry] + entries
        if let data = try? JSONEncoder().encode(Array(all.prefix(limit))) { defaults.set(data, forKey: key) }
        NotificationCenter.default.post(name: changed, object: nil)
    }

    static var entries: [Entry] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    // Posted after every record, so an open "AI in Beacon" screen can redraw.
    static let changed = Notification.Name("beacon.ailog.changed")
}

extension AiAnswer {
    // Where the SDK says this answer ran, in the log's words.
    var source: String { ranOnDevice ? "on_device" : "in_cloud" }
}
