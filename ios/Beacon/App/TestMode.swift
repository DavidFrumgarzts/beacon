import Foundation

// Test mode exists ONLY in the simulator on a Mac (debug builds), where nothing can be dialed. On every real iPhone,
// debug builds too, alerts really go to her people and the emergency buttons really call.
enum TestMode {
    static let isOn: Bool = {
        #if DEBUG && targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }()

    // Debug builds only, for filming on a real iPhone: `-noCalls YES` keeps family alerts real but never
    // opens the dialer, so nobody calls the police by accident. The call buttons then do nothing.
    static let noCalls: Bool = {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "noCalls")
        #else
        return false
        #endif
    }()

    static var onSimulator: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }

    // The first sentence of every test-mode note about alerts.
    static let noAlerts = "Test mode: no real alerts."

    // Shown instead of dialing a number.
    static func wouldCall(_ number: String) -> String {
        "Test mode: would call \(number). Nothing was dialed."
    }
}

// Debug builds only: launch with `-showAi YES` to put "AI in Beacon" in the More drawer. It shows which model
// answered each time. Off by default, and never in a release build, so travelers don't see it.
enum AiDebug {
    static let isOn: Bool = {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "showAi")
        #else
        return false
        #endif
    }()
}
