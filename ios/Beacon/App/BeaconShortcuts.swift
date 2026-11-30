import AppIntents

// The two Siri / Spotlight / Action button shortcuts, ready with no setup. Both only open a screen.
struct BeaconShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenBeaconSosIntent(), phrases: ["Open \(.applicationName) SOS", "Open SOS in \(.applicationName)"],
                    shortTitle: "Open Beacon SOS", systemImageName: "sos")
        AppShortcut(intent: AskBeaconIntent(), phrases: ["Ask \(.applicationName)", "Open Ask \(.applicationName)"],
                    shortTitle: "Ask Beacon", systemImageName: "bubble.left")
    }
}
