import Foundation

// "AI in Beacon": the last 20 AI answers, kept on this iPhone only. Which feature asked, where the answer
// ran ("on_device", "in_cloud", or nil when no model answered) and the feature's mode. Never the prompt
// or the answer text. Same shape and key as the web's aiLog() in web/js/ai.js.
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
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    static func record(feature: String, source: String?, mode: String) {
        let all = [Entry(feature: feature, source: source, mode: mode, date: Date())] + entries
        if let data = try? JSONEncoder().encode(Array(all.prefix(maxEntries))) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
