import SwiftUI

// The tag on each line of "AI in Beacon" (debug builds with `-showAi YES`, see AiDebug) that says what wrote
// it: Apple's model on this iPhone, Gemini in the cloud, or no AI. Travelers don't see it anywhere.
struct InferenceBadge: View {
    var ranOnDevice: Bool?   // nil = no AI wrote this
    var noAiLabel = "No AI: saved answer"

    var body: some View {
        let (text, icon, tint, back): (String, String, Color, Color) = switch ranOnDevice {
        case .some(true): ("On device", "iphone", BeaconColors.green, BeaconColors.greenTint)
        case .some(false): ("Cloud", "cloud", BeaconColors.primary, BeaconColors.primaryTint)
        case .none: (noAiLabel, "doc.text", BeaconColors.textMuted, BeaconColors.surfaceAlt)
        }
        Label(text, systemImage: icon)
            .beaconFont(.inter(12, 600, .caption))
            .foregroundStyle(tint)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(back)
            .clipShape(Capsule())
            .accessibilityLabel("Written: \(text)")
    }
}
