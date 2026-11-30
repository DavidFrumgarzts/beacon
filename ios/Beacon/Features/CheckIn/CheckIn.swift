import Foundation

// "I'm OK": a push alert to her people, with her location unless she paused location sharing.
// The words are fixed on the server (backend/functions/texts.js).
@MainActor
enum CheckIn {
    static func fields(store: LocalStore, here: GeoPoint?, paused: Bool) -> FamilyAlerts.Fields {
        let at = paused ? nil : here
        return FamilyAlerts.Fields(name: store.profile.displayName, lat: at?.lat, lng: at?.lng)
    }

    // What she sees after tapping it. It never says someone has seen it.
    static func result(_ outcome: FamilyAlerts.Outcome, testMode: Bool) -> String {
        if testMode { return "\(TestMode.noAlerts) \"I'm OK\" was not sent." }
        switch outcome {
        case .sent(let count) where count > 0: return "\"I'm OK\" was sent to \(count) \(count == 1 ? "phone" : "phones")."
        case .offline, .waiting: return "Not sent. Beacon needs internet to send \"I'm OK\"."
        case .sent, .nobody: return "Not sent. None of your people has turned on Beacon alerts yet."
        }
    }
}
