import FirebaseAILogic
import Foundation
#if canImport(FoundationModels)
import FoundationModels

// The booking reader's answer shape (structured output, BOOKING_SCHEMA on the web). The model is held to it,
// on the iPhone and in the cloud.
@available(iOS 26.0, *)
@Generable
struct BookingAnswer {
    @Guide(description: "The hotel's name, copied exactly")
    var hotel: String
    @Guide(description: "Street and town, as written")
    var address: String
    @Guide(description: "Town or city")
    var city: String
    var country: String
    @Guide(description: "YYYY-MM-DD, or empty")
    var checkIn: String
    @Guide(description: "YYYY-MM-DD, or empty")
    var checkOut: String
}
#endif

// What the booking reader returns: the fields, and where the SDK says it ran.
struct BookingRead: Sendable {
    var fields: BookingFields
    var ranOnDevice: Bool
}

extension AiModels {
    // Reads a booking with Firebase AI Logic, in the feature's mode:
    //   onlyOnDevice   -> Apple's model only (never the cloud), and only when it is ready on this iPhone;
    //   preferOnDevice -> the hybrid model: on the iPhone first, Gemini in the cloud as fallback.
    // nil when no model answers; the caller then uses the plain reading (Booking.readPlain).
    static func readBooking(_ prompt: String, mode: AiMode, timeoutSeconds: Double = 30) async -> BookingRead? {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *) else { return nil }
        if mode == .onlyOnDevice && onDevice != .ready { return nil }
        let cloud = cloudModel, deviceVersion = onDeviceModelVersion
        guard let freeAi = await freeAi else {
            // No AI project on this iPhone (no BeaconAI-Info.plist): Apple's model straight from Apple's framework.
            guard mode != .onlyInCloud, onDevice == .ready else { return nil }
            return try? await withTimeout(seconds: timeoutSeconds) {
                let answer = try await LanguageModelSession().respond(to: prompt, generating: BookingAnswer.self).content
                return BookingRead(fields: fields(answer), ranOnDevice: true)
            }
        }
        return try? await withTimeout(seconds: timeoutSeconds) {
            let session = switch mode {
            case .onlyOnDevice: freeAi.generativeModelSession(model: .systemModel())
            case .preferOnDevice: freeAi.generativeModelSession(model: .hybridModel(primary: .systemModel(), secondary: .geminiModel(name: cloud)))
            case .onlyInCloud: freeAi.generativeModelSession(model: .geminiModel(name: cloud))
            }
            let response = try await session.respond(to: prompt, generating: BookingAnswer.self)
            return BookingRead(fields: fields(response.content), ranOnDevice: response.rawResponse.modelVersion == deviceVersion)
        }
        #else
        return nil
        #endif
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func fields(_ a: BookingAnswer) -> BookingFields {
        BookingFields(hotel: a.hotel, address: a.address, city: a.city, country: a.country, checkIn: a.checkIn, checkOut: a.checkOut)
    }
    #endif
}
