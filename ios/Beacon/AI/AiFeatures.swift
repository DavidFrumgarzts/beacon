import Foundation

// Where each AI job is allowed to run, on purpose (the iOS twin of web/js/ai.js FEATURES; same keys,
// names and reasons, so the "AI in Beacon" screen and the log read the same on every platform):
//   preferOnDevice  everyday answers: on this iPhone with Apple Intelligence, the cloud otherwise;
//   onlyOnDevice    private things (her location, real booking emails): never sent to a cloud model;
//   onlyInCloud     what needs a big model's knowledge; done once online and saved for offline.
enum AiMode: String, Sendable, CaseIterable {
    case preferOnDevice = "prefer_on_device"
    case onlyOnDevice = "only_on_device"
    case onlyInCloud = "only_in_cloud"

    // How the mode reads on the "AI in Beacon" screen.
    var words: String {
        switch self {
        case .preferOnDevice: "This iPhone first, the cloud if it can't"
        case .onlyOnDevice: "This iPhone only"
        case .onlyInCloud: "Cloud only"
        }
    }
}

struct AiFeature: Equatable, Sendable, Identifiable {
    var key: String
    var name: String
    var mode: AiMode
    var why: String
    var id: String { key }
}

enum AiFeatures {
    static let ask = AiFeature(key: "ask", name: "Ask Beacon", mode: .preferOnDevice, why: "Must work with no signal. The cloud helps when this device has no model.")
    static let sos = AiFeature(key: "sos", name: "SOS message", mode: .preferOnDevice, why: "Seconds matter and the signal may be gone.")
    // Differs from the web: Firebase AI Logic on iOS can't give Apple's on-device model a photo, so photos always go to the cloud.
    static let scan = AiFeature(key: "scan", name: "Scam photo check", mode: .onlyInCloud, why: "On iPhone, photos are checked by cloud AI. With no signal, type what you see instead.")
    static let checkin = AiFeature(key: "checkin", name: "Check-in answer", mode: .onlyOnDevice, why: "Her location never goes to a cloud model.")
    static let booking = AiFeature(key: "booking", name: "Booking reader", mode: .onlyOnDevice, why: "Your emails stay on this device.")
    static let bookingSample = AiFeature(key: "bookingSample", name: "Booking reader (sample)", mode: .preferOnDevice, why: "The sample is made-up text, so the cloud may help.")
    static let summary = AiFeature(key: "summary", name: "Family summary", mode: .onlyOnDevice, why: "Her location and updates stay on the family's computer.")
    static let cityScams = AiFeature(key: "cityScams", name: "Scams in a city", mode: .onlyInCloud, why: "Needs a big model's knowledge. Done once online, saved for offline.")

    // iOS only (the web app has no safe walk note yet), so not in web/js/ai.js FEATURES.
    static let walkNote = AiFeature(key: "walkNote", name: "Safe walk note", mode: .onlyOnDevice, why: "It says where you are walking tonight, so it never goes to a cloud model.")
    static let iPhoneOnly = [walkNote]

    static let all = [ask, sos, scan, checkin, booking, bookingSample, summary, cityScams] + iPhoneOnly

    static func named(_ key: String) -> AiFeature? { all.first { $0.key == key } }
    // Unknown feature: the safe side (never the cloud).
    static func mode(_ key: String) -> AiMode { named(key)?.mode ?? .onlyOnDevice }
}
