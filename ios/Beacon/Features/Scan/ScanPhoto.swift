import SwiftUI
import UIKit

// HYBRID AI with a photo: which saved scam (if any) the photo shows. Mode from AiMode ("scan" = prefer on
// device, as on the web). When no model answers, or the answer isn't readable, it returns nil and the screen
// asks her to say what she sees (plain rules over the same list).
enum ScanPhoto {
    static let feature = "scan"

    struct Result: Equatable, Sendable {
        var verdict: ScamVerdict
        var ranOnDevice: Bool
    }

    static func check(jpeg: Data, city: String, scams: [ScamWarning]) async -> Result? {
        let mode = AiMode.of(feature)
        guard let ai = try? await AiModels.askAboutImage(ScamCheck.matchPrompt(city: city, scams: scams), jpeg: jpeg, mode: mode),
              let match = ScamCheck.readMatch(ai.text, scams: scams) else { return nil }
        AiLog.record(feature: feature, source: AiMode.source(ranOnDevice: ai.ranOnDevice), mode: mode.rawValue)
        return Result(verdict: ScamCheck.verdict(for: match), ranOnDevice: ai.ranOnDevice)
    }
}

// A phone photo is far bigger than a model needs: a JPEG at most 1024 px wide or tall, like the web's smallJpeg.
enum SmallJpeg {
    static let maxSide: CGFloat = 1024

    static func size(for size: CGSize) -> CGSize {
        let scale = min(1, maxSide / max(size.width, size.height, 1))
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    static func make(_ image: UIImage, quality: CGFloat = 0.85) -> Data? {
        let target = size(for: image.size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: target, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
        return small.jpegData(compressionQuality: quality)
    }
}

// The camera, through UIKit's picker (SwiftUI has none). On the simulator there is no camera: `isAvailable` is false.
struct CameraPicker: UIViewControllerRepresentable {
    var onPhoto: (UIImage?) -> Void

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPhoto: onPhoto) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onPhoto: (UIImage?) -> Void
        init(onPhoto: @escaping (UIImage?) -> Void) { self.onPhoto = onPhoto }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onPhoto(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onPhoto(nil) }
    }
}
