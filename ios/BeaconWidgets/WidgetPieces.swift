import SwiftUI
import WidgetKit

// Small pieces the Live Activities and widgets share, drawn with the app's colors, fonts and corners.

// The round red SOS mark (Figma "Glyph/SOS").
struct SosGlyph: View {
    var size: CGFloat

    var body: some View {
        Text("SOS").font(BeaconFonts.sora(size * 0.32, weight: 700)).foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(BeaconColors.red))
            .accessibilityHidden(true)
    }
}

// Time since the SOS started. The system counts, so it keeps running while Beacon is closed.
struct Elapsed: View {
    var since: Date
    var size: CGFloat
    var color: Color = .white

    var body: some View {
        Text(since, style: .timer).font(BeaconFonts.sora(size, weight: 600)).monospacedDigit().foregroundStyle(color)
            .multilineTextAlignment(.trailing).lineLimit(1).minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityLabel(Text("Time since it started"))
    }
}

// Opens the app and does nothing else.
struct OpenBeaconButton: View {
    var color: Color
    var link: DeepLink

    var body: some View {
        Link(destination: link.url) {
            Text("Open Beacon").font(BeaconFonts.inter(15, weight: 600)).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(color, in: RoundedRectangle(cornerRadius: BeaconRadius.button, style: .continuous))
        }
    }
}

// The mark, title and detail in the expanded island. They go below the camera when there's no room beside it.
struct IslandTitle<Mark: View>: View {
    var title: String
    var detail: String
    @ViewBuilder var mark: () -> Mark

    var body: some View {
        HStack(spacing: 10) {
            mark()
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(BeaconFonts.sora(17, weight: 600)).foregroundStyle(.white)
                Text(detail).font(BeaconFonts.inter(13, weight: 400)).foregroundStyle(.white.opacity(0.8))
            }
            .lineLimit(1).minimumScaleFactor(0.75)
        }
        .dynamicIsland(verticalPlacement: .belowIfTooWide)
        .padding(.leading, 4)
    }
}

extension View {
    // Beacon's paper color behind a Lock Screen card. iOS 27 turns activityBackgroundTint into tinted glass
    // (paper comes out mustard, and grey text is hard to read), so the card paints its own solid background.
    func paperCard() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(BeaconColors.background)
            .activityBackgroundTint(.white)
    }
}
