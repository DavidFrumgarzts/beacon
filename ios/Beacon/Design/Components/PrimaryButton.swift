import SwiftUI

// Full-width button for the one main action on a screen, in the picture look (PictureBox.swift): flat color,
// a dark outline, standing on the step. Blue by default; pass color: BeaconColors.red only for emergency
// actions (send SOS, call police).
struct PrimaryButton: View {
    var label: String
    var color: Color = BeaconColors.primary
    var enabled: Bool = true
    var height: CGFloat = BeaconSize.button
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            // At the default text size this is exactly `height` tall; with larger text it grows
            // (and wraps onto a second line) instead of clipping the label.
            Text(label).style(.label, color: enabled ? .white : BeaconColors.textMuted)
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .frame(maxWidth: .infinity).frame(minHeight: height)
        }
        .buttonStyle(PictureButtonStyle(radius: BeaconRadius.button, fill: enabled ? color : BeaconColors.border))
        .disabled(!enabled)
    }
}

// The white button for the second choice on a screen (the website's "quiet" button): same size and step.
struct SecondaryButton: View {
    var label: String
    var enabled: Bool = true
    var fill: Color = BeaconColors.surface   // on a white card, the paper color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label).style(.label, color: enabled ? BeaconColors.text : BeaconColors.textMuted)
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .frame(maxWidth: .infinity).frame(minHeight: BeaconSize.button)
        }
        .buttonStyle(PictureButtonStyle(radius: BeaconRadius.button, fill: fill))
        .disabled(!enabled)
    }
}

// A plain text button (the website's "link"): Skip, Back, Remove, "Copy the link".
struct LinkButton: View {
    var label: String
    var color: Color = BeaconColors.text
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label).beaconFont(.label).foregroundStyle(color)
                .frame(minWidth: BeaconSize.minTap, minHeight: BeaconSize.minTap, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
