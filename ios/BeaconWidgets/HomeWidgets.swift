import SwiftUI
import WidgetKit

// The Home Screen and Lock Screen widgets (Figma "Build version"). They are fixed pictures with links: with no
// App Group they can't know her city, its police number or an SOS, so they never show one. Every tap only opens
// Beacon. For an SOS she still holds the button, and for "I'm OK" she still taps it and presses send.
struct BeaconWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BeaconWidget", provider: OneEntry()) { _ in BeaconWidgetView() }
            .configurationDisplayName("Beacon")
            .description("Open SOS, Ask Beacon or I'm OK. Nothing is sent from the widget.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct BeaconLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BeaconLockWidget", provider: OneEntry()) { _ in LockWidgetView() }
            .configurationDisplayName("Beacon SOS")
            .description("Opens Beacon. You still hold to start an SOS.")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// Nothing on the widgets changes, so there is one entry, forever.
struct OneEntry: TimelineProvider {
    struct Entry: TimelineEntry { let date: Date }
    func placeholder(in context: Context) -> Entry { Entry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(date: .now)], policy: .never))
    }
}

// Light, dark, and the Home Screen's tinted and clear looks. Those two turn every color into one, so a solid red
// button would hide its white text: there, buttons are see-through instead.
private struct WidgetLook {
    var background = BeaconColors.surface, card = BeaconColors.background
    var text = BeaconColors.text, muted = BeaconColors.textMuted
    var sos = BeaconColors.red
    var flat = false

    init(scheme: ColorScheme, mode: WidgetRenderingMode) {
        if mode != .fullColor {
            card = .white.opacity(0.14); text = .white; muted = .white.opacity(0.8); sos = .white.opacity(0.28); flat = true
        } else if scheme == .dark {
            background = BeaconColors.night; card = BeaconColors.nightLine; text = .white; muted = .white.opacity(0.78)
        }
    }
}

private struct BeaconWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let look = WidgetLook(scheme: scheme, mode: mode)
        Group {
            if family == .systemMedium { MediumWidget(look: look, dark: scheme == .dark).widgetURL(DeepLink.home.url) }
            else { SmallWidget(look: look).widgetURL(DeepLink.sos.url) }   // a small widget is one tap target
        }
        .containerBackground(look.background, for: .widget)
    }
}

private struct SmallWidget: View {
    var look: WidgetLook

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Beacon").font(BeaconFonts.sora(19, weight: 600)).foregroundStyle(look.text)
            Text("Opens the app. You still hold to start.").font(BeaconFonts.inter(13, weight: 400)).foregroundStyle(look.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Text("Open SOS").font(BeaconFonts.sora(16, weight: 600)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(look.sos, in: RoundedRectangle(cornerRadius: BeaconRadius.button, style: .continuous))
                .widgetAccentable()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Open SOS in Beacon. You still hold to start.")
    }
}

private struct MediumWidget: View {
    var look: WidgetLook
    var dark: Bool

    var body: some View {
        HStack(spacing: BeaconSpacing.cards) {
            Link(destination: DeepLink.sos.url) {
                VStack(alignment: .leading, spacing: 2) {
                    Image(systemName: "sos").font(.system(size: 26, weight: .bold)).accessibilityHidden(true)
                    Spacer(minLength: 0)
                    Text("Open SOS").font(BeaconFonts.sora(18, weight: 600))
                    Text("Then hold to start").font(BeaconFonts.inter(13, weight: 500))
                }
                .lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(.white)
                .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(look.sos, in: RoundedRectangle(cornerRadius: BeaconRadius.button, style: .continuous))
            }
            .widgetAccentable()
            VStack(spacing: BeaconSpacing.cards) {
                row("Ask Beacon", "Type a question", "bubble.left", BeaconColors.primary, BeaconColors.primaryTint, .ask)
                row("I'm OK", "You press send", "checkmark", BeaconColors.green, BeaconColors.greenTint, .ok)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func row(_ title: String, _ detail: String, _ icon: String, _ tint: Color, _ back: Color, _ link: DeepLink) -> some View {
        Link(destination: link.url) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(look.flat || dark ? .white : tint)
                    .frame(width: 34, height: 34)
                    .background(look.flat || dark ? .white.opacity(0.16) : back, in: RoundedRectangle(cornerRadius: BeaconRadius.smallTile, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(BeaconFonts.inter(15, weight: 600)).foregroundStyle(look.text)
                    Text(detail).font(BeaconFonts.inter(12, weight: 400)).foregroundStyle(look.muted)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(look.card, in: RoundedRectangle(cornerRadius: BeaconRadius.button, style: .continuous))
        }
    }
}

// On the Lock Screen iOS picks the color, so these use plain text and the system's own background.
private struct LockWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text("Beacon").font(BeaconFonts.inter(13, weight: 600))
                    Text("Open SOS").font(BeaconFonts.sora(18, weight: 600)).widgetAccentable()
                    Text("Then hold to start").font(BeaconFonts.inter(13, weight: 400)).opacity(0.8)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("Open Beacon SOS", systemImage: "sos")
            default:
                ZStack {
                    AccessoryWidgetBackground()
                    Text("SOS").font(BeaconFonts.sora(18, weight: 700)).minimumScaleFactor(0.7).widgetAccentable()
                }
            }
        }
        .accessibilityLabel("Open SOS in Beacon. You still hold to start.")
        .widgetURL(DeepLink.sos.url)
        .containerBackground(.clear, for: .widget)
    }
}
