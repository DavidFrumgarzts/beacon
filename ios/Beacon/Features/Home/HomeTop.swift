import SwiftUI

// The one bar at the top of Home: Beacon's lighthouse, "Ask Beacon anything" and the blue arrow.
// The whole bar is one button that opens Ask Beacon.
struct HomeAskBar: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image("beacon_mark").resizable().frame(width: 26, height: 26)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)).accessibilityHidden(true)
                Text("Ask Beacon anything").style(.body, color: BeaconColors.textMuted).lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.right").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .pictureBox(15, fill: BeaconColors.primary)
                    .accessibilityHidden(true)
            }
            .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 6)
            .frame(minHeight: 60)
        }
        .buttonStyle(PictureButtonStyle(radius: BeaconRadius.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ask Beacon anything")
        .accessibilityAddTraits(.isButton)
    }
}

// Under the bar, only until Beacon knows where she is.
struct HomeLocationHint: View {
    var denied: Bool

    var body: some View {
        Text(denied ? "Turn on location so Beacon knows which city you're in." : "Finding where you are…")
            .style(.small, color: BeaconColors.text).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .pictureBox(BeaconRadius.tile)
    }
}
