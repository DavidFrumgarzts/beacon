import Foundation

// Where each AI feature may run, on purpose. Same modes and the same map as FEATURES in web/js/ai.js:
//   preferOnDevice  everyday answers: on this iPhone when Apple's model is there, the cloud otherwise;
//   onlyOnDevice    private things (real booking emails, her location): never sent to a cloud model;
//   onlyInCloud     what needs a big model's knowledge; done once online and saved for offline.
enum AiMode: String, Sendable {
    case preferOnDevice = "prefer_on_device"
    case onlyOnDevice = "only_on_device"
    case onlyInCloud = "only_in_cloud"
}

enum AiFeature: String, Sendable {
    case booking, bookingSample

    var mode: AiMode {
        switch self {
        case .booking: .onlyOnDevice          // her emails stay on this iPhone
        case .bookingSample: .preferOnDevice  // made-up text, so the cloud may help
        }
    }
}
