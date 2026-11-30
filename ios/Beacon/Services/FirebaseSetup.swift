import FirebaseAppCheck
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import Foundation

// Starts Firebase once, at launch: App Check first (every AI call needs its token), then the app,
// offline storage for Firestore, and an anonymous sign-in so this phone can own its trip.
@MainActor
enum FirebaseSetup {
    private(set) static var started = false
    // The Firebase project used only for AI: no billing account, so its cloud model (Gemini Developer API,
    // free tier) can never cost money. Its settings come from BeaconAI-Info.plist (git-ignored, like
    // GoogleService-Info.plist). nil without that file: answers then come from the iPhone or the saved rules.
    private(set) static var aiApp: FirebaseApp?

    static func start() {
        guard !started, aiApp == nil else { return }
        setAppCheckProvider()
        startAiApp()
        // No GoogleService-Info.plist (it is git-ignored and only the team has it): run without Firebase.
        // FirebaseApp.configure() would crash at launch. Ask Beacon and the SOS sentence then use Apple's
        // on-device model directly (AiModels), or the saved answers; no family link is written.
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            SyncLog.note("no GoogleService-Info.plist: Firebase is off (no cloud AI, no family link)")
            return
        }
        FirebaseApp.configure()
        started = true

        // Keep writes on the phone when there is no connection, and send them when it is back.
        let settings = FirestoreSettings()
        settings.cacheSettings = PersistentCacheSettings()
        Firestore.firestore().settings = settings

        signIn()
    }

    // App Check comes before any Firebase app: every AI call needs its token.
    private static func setAppCheckProvider() {
        #if DEBUG
        // Debug builds: the debug provider. Its token is printed once (below); register it in the Firebase
        // console > App Check > Apps > Beacon iOS > Manage debug tokens, in both projects. Until then every
        // cloud AI call is refused, and Beacon answers from the iPhone or its saved rules instead.
        // A token given for this launch (the FIRAAppCheckDebugToken environment variable) is kept on the phone, where
        // the SDK keeps its own, so Beacon still reaches Firebase when it is opened from the Home Screen.
        if let given = ProcessInfo.processInfo.environment["FIRAAppCheckDebugToken"], !given.isEmpty {
            UserDefaults.standard.set(given, forKey: "GACAppCheckDebugToken")
        }
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        // Release builds: App Attest (needs the app registered for App Attest in the console).
        AppCheck.setAppCheckProviderFactory(AppAttestFactory())
        #endif
    }

    private static func startAiApp() {
        guard let path = Bundle.main.path(forResource: "BeaconAI-Info", ofType: "plist"), let options = FirebaseOptions(contentsOfFile: path) else {
            SyncLog.note("no BeaconAI-Info.plist: no cloud AI")
            return
        }
        FirebaseApp.configure(name: "beacon-ai", options: options)
        aiApp = FirebaseApp.app(name: "beacon-ai")
        #if DEBUG
        printDebugTokenOnce()
        #endif
    }

    // Anonymous: no name, no email. The uid only proves "this phone wrote this trip".
    static func signIn() {
        guard started, Auth.auth().currentUser == nil else { return }
        Auth.auth().signInAnonymously { _, error in
            if let error { SyncLog.note("anonymous sign-in failed, will retry when online: \(error.localizedDescription)") } else { SyncLog.note("signed in anonymously") }
        }
    }

    static var uid: String? { started ? Auth.auth().currentUser?.uid : nil }

    // The sign-in at launch may still be running (or failed while offline): try again and wait up to 10 s.
    static func waitForSignIn() async {
        guard started else { return }
        signIn()
        for _ in 0..<20 where uid == nil { try? await Task.sleep(nanoseconds: 500_000_000) }
    }

    #if DEBUG
    private static func printDebugTokenOnce() {
        let key = "appCheckDebugTokenPrinted"
        guard !UserDefaults.standard.bool(forKey: key), let app = aiApp, let provider = AppCheckDebugProvider(app: app) else { return }
        print("Beacon App Check debug token (register it in the Firebase console > App Check > Apps > Manage debug tokens): \(provider.localDebugToken())")
        UserDefaults.standard.set(true, forKey: key)
    }
    #endif
}

#if !DEBUG
private final class AppAttestFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> (any AppCheckProvider)? { AppAttestProvider(app: app) }
}
#endif
