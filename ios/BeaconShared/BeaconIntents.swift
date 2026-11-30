import AppIntents

// What Siri, Shortcuts, Spotlight and the Control Center button can do: open a screen, and nothing else. They
// follow the same rule as the beacon:// links, so "Open Beacon SOS" never starts one. Both targets need this
// file: iOS shows the button from the extension, then opens the app and runs `perform` there.
struct OpenBeaconSosIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Beacon SOS"
    static let description = IntentDescription("Opens Beacon at Hold for SOS. It doesn't start an SOS: you still hold the button.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        DeepLinkInbox.shared.open(.sos)
        return .result()
    }
}

struct AskBeaconIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Beacon"
    static let description = IntentDescription("Opens Ask Beacon, ready for you to type a question.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        DeepLinkInbox.shared.open(.ask)
        return .result()
    }
}
