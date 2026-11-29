import Foundation

// "AI in Beacon": the last 20 AI answers, kept on this iPhone only. No prompt and no answer text: just which
// feature asked, where it ran ("on_device" / "in_cloud", nil when not known) and the feature's mode.
// Same key and shape as the web's aiLog() in web/js/ai.js.
enum AiLog {
    struct Entry: Codable, Equatable, Sendable {
        var feature: String
        var source: String?
        var mode: String
        var date: Date
    }

    static let key = "beacon.ailog"
    static let maxEntries = 20

    // Newest first.
    static var entries: [Entry] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    static func record(feature: String, source: String?, mode: String) {
        let all = [Entry(feature: feature, source: source, mode: mode, date: Date())] + entries
        if let data = try? JSONEncoder().encode(Array(all.prefix(maxEntries))) { UserDefaults.standard.set(data, forKey: key) }
    }
}
