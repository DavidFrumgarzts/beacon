import ActivityKit
import SwiftUI
import WidgetKit

// A safe walk on the Lock Screen and in the Dynamic Island (Figma "Build version"): where to, how long, and
// when that time is up. The bar and countdown are the planned walking TIME, never her position, and it says so.
struct WalkLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WalkActivityAttributes.self) { context in
            WalkLockScreen(walk: context.attributes, words: WalkWords(context))
                .paperCard()
                .activitySystemActionForegroundColor(BeaconColors.text)
                .widgetURL(DeepLink.home.url)
        } dynamicIsland: { context in
            let walk = context.attributes, words = WalkWords(context)
            return DynamicIsland {
                // iOS cuts the expanded island off at 160 pt, so there's no button: tapping it opens Beacon.
                DynamicIslandExpandedRegion(.leading) {
                    if !words.arrived {
                        Text("Planned time").font(BeaconFonts.inter(13, weight: 500)).foregroundStyle(.white.opacity(0.8))
                            .lineLimit(1).minimumScaleFactor(0.75).padding(.leading, 12).padding(.top, 4)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if !words.arrived { TimeLeft(walk: walk, size: 17).frame(width: 64).padding(.trailing, 4) }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 12) {
                        IslandTitle(title: words.title, detail: words.detail) { WalkTile(arrived: words.arrived, onBlack: true, size: 40) }
                        if !words.arrived { PlannedTimeBar(walk: walk, onBlack: true).padding(.horizontal, 4) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4).padding(.bottom, 6)
                }
            } compactLeading: {
                Image(systemName: words.arrived ? "checkmark" : "figure.walk").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(WalkTile.tint(arrived: words.arrived, onBlack: true)).padding(.leading, 2)
            } compactTrailing: {
                if words.arrived { Text("There").font(BeaconFonts.inter(14, weight: 600)).foregroundStyle(.white) }
                else { TimeLeft(walk: walk, size: 14).frame(width: 44) }
            } minimal: {
                Image(systemName: words.arrived ? "checkmark" : "figure.walk").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(WalkTile.tint(arrived: words.arrived, onBlack: true))
            }
            .widgetURL(DeepLink.home.url)
            .keylineTint(BeaconColors.primary)
        }
    }
}

// The activity goes stale when the planned time is up. That says nothing about where she is, so neither does this.
struct WalkWords {
    var title: String
    var detail: String
    var note: String
    var arrived: Bool

    init(_ context: ActivityViewContext<WalkActivityAttributes>) {
        arrived = context.state.arrived
        let timeUp = context.isStale && !arrived
        title = context.state.title
        detail = timeUp ? "The planned time is up." : context.state.detail
        note = arrived ? "" : timeUp ? "Open Beacon to see where you are." : "Planned time. Beacon checks where you are only while it's open."
    }
}

private struct WalkLockScreen: View {
    var walk: WalkActivityAttributes
    var words: WalkWords

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                WalkTile(arrived: words.arrived, onBlack: false, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(words.title).font(BeaconFonts.sora(18, weight: 600)).foregroundStyle(BeaconColors.text)
                    Text(words.detail).font(BeaconFonts.inter(14, weight: 500)).foregroundStyle(BeaconColors.text)
                }
                .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                if !words.arrived { TimeLeft(walk: walk, size: 18, color: BeaconColors.text).frame(width: 68) }
            }
            if !words.arrived {
                PlannedTimeBar(walk: walk, onBlack: false)
                Text(words.note).font(BeaconFonts.inter(13, weight: 400)).foregroundStyle(BeaconColors.textMuted)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
    }
}

private struct WalkTile: View {
    var arrived: Bool
    var onBlack: Bool
    var size: CGFloat

    static func tint(arrived: Bool, onBlack: Bool) -> Color {
        if arrived { return onBlack ? Color(hex: 0x4CCB93) : BeaconColors.green }
        return onBlack ? Color(hex: 0x7FA4FF) : BeaconColors.primary   // a lighter blue, easy to see on black
    }

    var body: some View {
        Image(systemName: arrived ? "checkmark" : "figure.walk").font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(Self.tint(arrived: arrived, onBlack: onBlack))
            .frame(width: size, height: size)
            .background(onBlack ? Color.white.opacity(0.14) : arrived ? BeaconColors.greenTint : BeaconColors.primaryTint,
                        in: RoundedRectangle(cornerRadius: BeaconRadius.tile, style: .continuous))
            .accessibilityHidden(true)
    }
}

// What is left of the planned walking time. The system counts down and stops at 0:00.
private struct TimeLeft: View {
    var walk: WalkActivityAttributes
    var size: CGFloat
    var color: Color = .white

    var body: some View {
        Text(timerInterval: walk.startedAt...walk.plannedArrival, countsDown: true)
            .font(BeaconFonts.sora(size, weight: 600)).monospacedDigit().foregroundStyle(color)
            .multilineTextAlignment(.trailing).lineLimit(1).minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityLabel(Text("Planned time left"))
    }
}

private struct PlannedTimeBar: View {
    var walk: WalkActivityAttributes
    var onBlack: Bool

    var body: some View {
        ProgressView(timerInterval: walk.startedAt...walk.plannedArrival, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
            .progressViewStyle(.linear)
            .tint(WalkTile.tint(arrived: false, onBlack: onBlack))
            .accessibilityLabel(Text("Planned walking time"))
    }
}
