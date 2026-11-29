import Foundation

// A short record of the AI answers Beacon wrote, for the "AI in Beacon" screen: which feature, where it ran
// ("on_device", "in_cloud", or nil when the plain rules answered), the feature's mode
// ("prefer_on_device", "only_on_device", "only_in_cloud") and when. Never the prompt or the answer text.
// Newest first, at most 20, kept in UserDefaults ("beacon.ailog"). Shared by every feature.
enum AiLog {
    struct Entry: Codable, Equatable, Sendable {
        var feature: String
        var source: String?
        var mode: String
        var date: Date
    }

    static let key = "beacon.ailog"
    static let max = 20

    static var entries: [Entry] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    static func record(feature: String, source: String?, mode: String) {
        let list = Array(([Entry(feature: feature, source: source, mode: mode, date: Date())] + entries).prefix(max))
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }
}
