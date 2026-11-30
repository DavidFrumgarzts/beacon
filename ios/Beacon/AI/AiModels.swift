import FirebaseAILogic
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// The AI models the whole app uses. Every AI call in Beacon for iOS goes through here.
// (The iOS twin of Android's ai/AiModels.kt.)
//
// 1. hybrid        -> runs ON THE IPHONE (Apple's Foundation Models, with Apple Intelligence) when it
//                     can, and falls back to Gemini in the cloud. Used for everything that should
//                     work with no signal: the SOS message and Ask Beacon. On-device input is text only.
// 2. cloudResearch -> CLOUD ONLY, with Google Search. Builds a city's safety pack while there is wifi.
//                     No iPhone screen uses it yet: area research uses the researchAreas Cloud Function.
//
// On-device inference only runs while the app is in the foreground, so nothing here is called from
// the background; background decisions are plain rules.
enum AiModels {
    // Cloud model name. Check the Firebase console's model list if this name is rejected.
    static let cloudModel = "gemini-3.5-flash-lite"
    // What `rawResponse.modelVersion` says when Apple's on-device model answered.
    static let onDeviceModelVersion = "apple-foundation-models-system-language-model"

    // The hybrid model's cloud side is free: the Gemini Developer API's free tier, in a Firebase project of
    // its own with no billing account (FirebaseSetup.aiApp).
    @MainActor static var freeAi: FirebaseAI? { FirebaseSetup.aiApp.map { FirebaseAI.firebaseAI(app: $0, backend: .googleAI()) } }
    // City research needs Google Search, which has no free quota, so it alone stays on the main project's
    // Agent Platform (Vertex AI) Gemini API, billed to the Google Cloud account. "global" is the only
    // location that has this model.
    private static var ai: FirebaseAI { FirebaseAI.firebaseAI(backend: .agentPlatform(location: "global")) }

    // Asks the hybrid model one question in the everyday mode (on the iPhone first, the cloud if it can't).
    static func askHybrid(_ prompt: String, timeoutSeconds: Double = 20) async throws -> AiAnswer {
        try await ask(prompt, mode: .preferOnDevice, timeoutSeconds: timeoutSeconds)
    }

    // Asks one question in a feature's mode (AiFeatures): the same rule as web/js/ai.js askAi.
    //   preferOnDevice -> hybridModel(primary: Apple's on-device model, secondary: Gemini)
    //   onlyOnDevice   -> Apple's on-device model only; refused at once when it isn't ready
    //   onlyInCloud    -> Gemini only
    // A new session per request: each question is single-turn, and a session would otherwise keep
    // (and resend) the chat history. Callers fall back to their plain rules on any error.
    static func ask(_ prompt: String, mode: AiMode, timeoutSeconds: Double = 20) async throws -> AiAnswer {
        if mode == .onlyOnDevice, onDevice != .ready { throw FirebaseOff() }
        // Without the AI project (no BeaconAI-Info.plist) the Firebase AI SDK can't be used at all:
        // ask Apple's on-device model directly, free and offline. A cloud-only job has nothing to ask.
        guard let freeAi = await freeAi else {
            if mode == .onlyInCloud { throw FirebaseOff() }
            return try await withTimeout(seconds: timeoutSeconds) { try await askOnDeviceOnly(prompt) }
        }
        return try await withTimeout(seconds: timeoutSeconds) {
            let model: any LanguageModelProvider = switch mode {
            case .preferOnDevice: HybridModelProvider.hybridModel(primary: FirebaseAI.SystemLanguageModel.systemModel(), secondary: GeminiModelProvider.geminiModel(name: cloudModel))
            case .onlyOnDevice: FirebaseAI.SystemLanguageModel.systemModel()
            case .onlyInCloud: GeminiModelProvider.geminiModel(name: cloudModel)
            }
            let session = freeAi.generativeModelSession(model: model)
            let response = try await session.respond(to: prompt)
            return AiAnswer(text: response.content.trimmingCharacters(in: .whitespacesAndNewlines),
                            ranOnDevice: response.rawResponse.modelVersion == onDeviceModelVersion)
        }
    }

    // ONLY ON THE IPHONE (web/js/ai.js ONLY_ON_DEVICE): private things, like her location for "How is she?".
    // Apple's model through Firebase AI Logic, never the cloud. Throws when this iPhone has no model
    // (or on the simulator): callers then use their plain rules.
    static func askOnlyOnDevice(_ prompt: String, timeoutSeconds: Double = 20) async throws -> AiAnswer {
        guard let freeAi = await freeAi else {
            return try await withTimeout(seconds: timeoutSeconds) { try await askOnDeviceOnly(prompt) }
        }
        return try await withTimeout(seconds: timeoutSeconds) {
            let response = try await freeAi.generativeModelSession(model: .systemModel()).respond(to: prompt)
            return AiAnswer(text: response.content.trimmingCharacters(in: .whitespacesAndNewlines),
                            ranOnDevice: response.rawResponse.modelVersion == onDeviceModelVersion)
        }
    }

    // Asks about a photo (the scam check). `mode` is the feature's mode from AiFeatures (web/js/ai.js FEATURES):
    // prefer on device = the hybrid model (if Apple's model can't take the image, the SDK falls back to the cloud),
    // only on device = Apple's model alone, only in cloud = Gemini alone. `jpeg` should already be small (SmallJpeg).
    // Throws when no model answers; callers use their plain rules.
    static func askAboutImage(_ prompt: String, jpeg: Data, mode: AiMode, timeoutSeconds: Double = 30) async throws -> AiAnswer {
        guard let freeAi = await freeAi else { throw FirebaseOff() }
        return try await withTimeout(seconds: timeoutSeconds) {
            let session = switch mode {
            case .preferOnDevice: freeAi.generativeModelSession(model: .hybridModel(primary: .systemModel(), secondary: .geminiModel(name: cloudModel)))
            case .onlyOnDevice: freeAi.generativeModelSession(model: .systemModel())
            case .onlyInCloud: freeAi.generativeModelSession(model: .geminiModel(name: cloudModel))
            }
            let response = try await session.respond(to: prompt, InlineDataPart(data: jpeg, mimeType: "image/jpeg"))
            return AiAnswer(text: response.content.trimmingCharacters(in: .whitespacesAndNewlines),
                            ranOnDevice: response.rawResponse.modelVersion == onDeviceModelVersion)
        }
    }

    // Cloud only, with Google Search, for researching a city (used when a pack is built on the phone).
    static func askCloudResearch(_ prompt: String) async throws -> String {
        guard await FirebaseSetup.started else { throw FirebaseOff() }
        let model = ai.generativeModel(modelName: cloudModel, tools: [Tool.googleSearch()])
        return try await model.generateContent(prompt).text ?? ""
    }

    // Apple's Foundation Models straight from Apple's framework (iOS 26+, Apple Intelligence on).
    // Used only when the AI project is off; otherwise the hybrid model above already runs it on the phone first.
    private static func askOnDeviceOnly(_ prompt: String) async throws -> AiAnswer {
        #if canImport(FoundationModels) && !targetEnvironment(simulator)
        if #available(iOS 26.0, *), case .available = FoundationModels.SystemLanguageModel.default.availability {
            let response = try await LanguageModelSession().respond(to: prompt)
            return AiAnswer(text: response.content.trimmingCharacters(in: .whitespacesAndNewlines), ranOnDevice: true)
        }
        #endif
        throw FirebaseOff()
    }

    // Is Apple's on-device model ready on this iPhone?
    static var onDevice: OnDeviceStatus {
        #if targetEnvironment(simulator)
        // Simulator results vary: an early check saw Apple's model refuse requests ("Simulator is not
        // supported"), but on Nov 29 the SDK reported two on-device answers from the Mac's Apple model.
        // It never counts as ready here, so on-device-only jobs that check this use their plain backups.
        return .simulator
        #else
        switch FirebaseAI.SystemLanguageModel.default.availability {
        case .available: return .ready
        case .unavailable(.appleIntelligenceNotEnabled): return .turnedOff
        case .unavailable(.modelNotReady): return .downloading
        case .unavailable: return .notSupported
        }
        #endif
    }
}

// Why (or why not) answers can be written on this iPhone, in words for the "get ready" step.
enum OnDeviceStatus: Equatable, Sendable {
    case ready, turnedOff, downloading, notSupported, simulator

    var line: String {
        switch self {
        case .ready: "Runs offline on this iPhone, with Apple Intelligence"
        case .turnedOff: "Apple Intelligence is off. Turn it on in Settings for answers with no signal"
        case .downloading: "Apple Intelligence is still downloading. It will be used when it is ready"
        case .notSupported: "This iPhone has no Apple Intelligence. Cloud AI when online, saved answers when not"
        case .simulator: "Simulator: answers come from this Mac's Apple model when it can, or cloud AI"
        }
    }

    var done: Bool { self != .downloading }
}

// Raised when an AI call needs Firebase and the app runs without it. Callers use their saved answers.
struct FirebaseOff: Error {}
