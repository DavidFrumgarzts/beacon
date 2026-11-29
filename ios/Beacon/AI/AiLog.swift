import Foundation

// The "AI in Beacon" log: which feature asked AI, where the answer ran, and in which mode. Never the prompt
// or the answer text. The newest 20, kept in UserDefaults ("beacon.ailog").
enum AiLog {
    struct Entry: Codable, Equatable, Sendable {
        var feature: String
        var source: String?     // "on_device", "in_cloud", or nil when plain rules answered
        var mode: String        // "prefer_on_device", "only_on_device", "only_in_cloud"
        var date: Date
    }

    static let key = "beacon.ailog"
    static let max = 20

    static var entries: [Entry] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    static func record(feature: String, source: String?, mode: String) {
        let list = [Entry(feature: feature, source: source, mode: mode, date: Date())] + entries
        if let data = try? JSONEncoder().encode(Array(list.prefix(max))) { UserDefaults.standard.set(data, forKey: key) }
    }
}
