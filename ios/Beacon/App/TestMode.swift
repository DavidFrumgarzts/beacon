import Foundation

// Test mode: Beacon behaves normally, but never texts or calls anyone for real. Messages is not
// opened (the screens show the text that would have gone out) and the police / ambulance buttons
// show the number instead of dialing it. Firestore writes still happen (they only reach the team's
// own Firebase project, and only when GoogleService-Info.plist is present).
//
//   Release builds              -> off, always.
//   Debug build, simulator      -> on, always (the simulator can't open Messages or dial anyway).
//   Debug build, real iPhone    -> on by default, so installing a debug build on a personal phone
//                                  can't text family or call 190 by accident. To test the real
//                                  Messages sheet and dialer on purpose, launch with `-realTexts YES`
//                                  (Xcode: Product > Scheme > Edit Scheme > Run > Arguments). The choice is
//                                  remembered, so it still holds when Beacon is opened from the Home Screen;
//                                  `-realTexts NO` turns test mode back on.
enum TestMode {
    static let isOn: Bool = {
        #if DEBUG
        #if targetEnvironment(simulator)
        return true
        #else
        return !UserDefaults.standard.bool(forKey: "realTexts")
        #endif
        #else
        return false
        #endif
    }()

    // Debug builds only, for filming on a real iPhone: `-noCalls YES` keeps texts and family alerts real but never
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

    // The first sentence of every test-mode note about texts. Never says "simulator" on a real phone.
    static var noTexts: String {
        onSimulator ? "Test mode: Messages is not available in the simulator." : "Test mode: no real texts."
    }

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
