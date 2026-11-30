import SwiftUI

// What the walking map ("Navigate") shows besides the map and Home's bar (HomeBar draws what is left and End, with
// SOS in its usual place). What it says and where the map looks: Logic/City/WalkGuide.swift.

// Over the map: what the route can't get around (always, until she ends the walk), and what is wrong right now.
// With nothing to say it isn't there at all.
struct GuideStrip: View {
    var warnings: [String]
    var message: String?
    var left: String?          // with large text: how far is left, because the bar's own text can't grow that much
    var maxHeight: CGFloat     // so it can never push SOS off a small screen

    var body: some View {
        if !(warnings.isEmpty && message == nil && left == nil) {
            FitScroll(maxHeight: maxHeight) {
                VStack(alignment: .leading, spacing: 8) {
                    WarningLines(lines: warnings)
                    if let message { Text(message).style(.label).fixedSize(horizontal: false, vertical: true) }
                    if let left { Text(left).style(.label).monospacedDigit().accessibilityHidden(true) }   // the bar says it too
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .pictureBox(BeaconRadius.card)
            .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.card, style: .continuous))
            // Larger text stops growing here, so the warnings fit above SOS.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }
}

// Only after she moved the map: follows her again.
struct RecenterButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "location.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(BeaconColors.primary).accessibilityHidden(true)
                Text("Recenter").style(.label).lineLimit(1)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
        }
        .buttonStyle(PictureButtonStyle(radius: BeaconRadius.button))
        .accessibilityHint("The map follows you again")
    }
}
