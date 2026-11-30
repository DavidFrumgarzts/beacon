import ActivityKit
import SwiftUI
import WidgetKit

// The SOS on the Lock Screen and in the Dynamic Island (Figma "Build version"). The only button opens Beacon.
struct SosLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SosActivityAttributes.self) { context in
            SosLockScreen(startedAt: context.attributes.startedAt, words: SosWords(context))
                .paperCard()
                .activitySystemActionForegroundColor(BeaconColors.text)
                .widgetURL(DeepLink.sos.url)
        } dynamicIsland: { context in
            let words = SosWords(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading, priority: 1) {
                    IslandTitle(title: words.title, detail: words.status) { SosGlyph(size: 40) }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Elapsed(since: context.attributes.startedAt, size: 17).frame(width: 64).padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    OpenBeaconButton(color: BeaconColors.red, link: .sos).padding(.top, 6)
                }
            } compactLeading: {
                HStack(spacing: 5) {
                    Circle().fill(BeaconColors.red).frame(width: 8, height: 8)
                    Text("SOS").font(BeaconFonts.inter(14, weight: 600)).foregroundStyle(.white)
                }
                .padding(.leading, 2)
            } compactTrailing: {
                Elapsed(since: context.attributes.startedAt, size: 14).frame(width: 44)
            } minimal: {
                Text("SOS").font(BeaconFonts.sora(10, weight: 700)).foregroundStyle(BeaconColors.red).minimumScaleFactor(0.6)
            }
            .widgetURL(DeepLink.sos.url)
            .keylineTint(BeaconColors.red)
        }
    }
}

// After a while with no update iOS may have closed Beacon, so the card stops repeating what it last knew.
struct SosWords {
    var title: String
    var status: String
    var note: String

    init(_ context: ActivityViewContext<SosActivityAttributes>) {
        title = context.isStale ? "SOS: check Beacon" : context.state.title
        status = context.state.status
        note = context.isStale ? "Not updated for a while. Open Beacon to check." : context.state.note
    }
}

private struct SosLockScreen: View {
    var startedAt: Date
    var words: SosWords

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SosGlyph(size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(words.title).font(BeaconFonts.sora(18, weight: 600)).foregroundStyle(BeaconColors.text)
                    Text(words.status).font(BeaconFonts.inter(14, weight: 500)).foregroundStyle(BeaconColors.text)
                }
                .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                Elapsed(since: startedAt, size: 18, color: BeaconColors.text).frame(width: 76)
            }
            if !words.note.isEmpty {
                Text(words.note).font(BeaconFonts.inter(13, weight: 400)).foregroundStyle(BeaconColors.textMuted).lineLimit(1).minimumScaleFactor(0.8)
            }
            OpenBeaconButton(color: BeaconColors.red, link: .sos)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
    }
}
