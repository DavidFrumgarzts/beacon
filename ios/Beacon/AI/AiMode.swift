import Foundation

// Each AI feature picks where it may run, on purpose. Same map and same raw values as FEATURES in web/js/ai.js:
//   preferOnDevice  everyday answers: on this iPhone when Apple's model is there, the cloud otherwise;
//   onlyOnDevice    private things (her location, real booking emails): never sent to a cloud model;
//   onlyInCloud     what needs a big model's knowledge; done once online and saved for offline.
enum AiMode: String, Sendable {
    case preferOnDevice = "prefer_on_device"
    case onlyOnDevice = "only_on_device"
    case onlyInCloud = "only_in_cloud"

    // The feature names are the web's keys, so the "AI in Beacon" log reads the same on both.
    static func of(_ feature: String) -> AiMode {
        switch feature {
        case "ask", "sos", "scan", "bookingSample": .preferOnDevice
        case "cityScams": .onlyInCloud
        default: .onlyOnDevice   // checkin, booking, summary, and any unknown feature: the safe side
        }
    }

    // What `AiAnswer.ranOnDevice` means for the log: "on_device", "in_cloud", or nil (no model answered).
    static func source(ranOnDevice: Bool?) -> String? {
        ranOnDevice.map { $0 ? "on_device" : "in_cloud" }
    }
}
