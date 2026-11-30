import SwiftUI
import UIKit

// A text (the family link) to hand to the iPhone's share sheet. Beacon itself sends no text messages:
// she picks the app and the person.
struct ShareRequest: Identifiable, Equatable {
    let id = UUID()
    var text: String
}

struct ShareSheet: UIViewControllerRepresentable {
    var request: ShareRequest
    var onFinish: @MainActor @Sendable (_ shared: Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [request.text], applicationActivities: nil)
        let onFinish = self.onFinish
        controller.completionWithItemsHandler = { _, completed, _, _ in
            Task { @MainActor in onFinish(completed) }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
