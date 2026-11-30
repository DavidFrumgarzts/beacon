import SwiftUI

// The one dark bar at the bottom of Home (web/live "dockbar"): Help, People, SOS, Home, More.
// Help and More open a drawer over the bar; the open one's label is underlined.
struct HomeBar: View {
    static let height: CGFloat = 66
    static let sosRise: CGFloat = 20      // how far the SOS button stands above the bar

    var open: HomeDrawer?
    var pointAtSos = false                // a beacon://sos link brought her here: ring the button for a moment
    var onTab: (HomeDrawer) -> Void
    var onPeople: () -> Void
    var goingHome: Bool                   // a route is being worked out
    var onHome: () -> Void
    var onSos: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            tab("Help", "lifepreserver", on: open == .help, hint: "Places to get help, I'm OK and the police") { onTab(.help) }
            tab("People", "person.2", hint: "Your link and who gets your SOS", onPeople)
            Color.clear.frame(maxWidth: .infinity).accessibilityHidden(true)   // SOS stands here
            tab("Home", "house", hint: "Shows the safe way back to where you're staying", onHome).disabled(goingHome)
            tab("More", "ellipsis", on: open == .more, hint: "Scan, where you're staying and more") { onTab(.more) }
        }
        .padding(.horizontal, 6)
        .frame(height: Self.height)
        .background(BeaconColors.text, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: BeaconColors.text.opacity(0.22), radius: 9, y: 6)
        .overlay(alignment: .top) {
            SosFab(action: onSos)
                .overlay(Circle().stroke(BeaconColors.red, lineWidth: 3).padding(-6).opacity(pointAtSos ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true))
                .offset(y: -Self.sosRise)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Beacon")
        // The labels are small on purpose; very large text would push them out of the bar.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func tab(_ label: String, _ icon: String, on: Bool? = nil, hint: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 20, weight: .medium)).frame(height: 24).accessibilityHidden(true)
                Text(label).font(BeaconFonts.inter(11, weight: 500)).underline(on == true).lineLimit(1)
            }
            .foregroundStyle(.white)
            .opacity(on == true ? 1 : 0.82)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
        .accessibilityValue(on.map { $0 ? "Open" : "Closed" } ?? "")
    }
}

// SOS: round, red, the only red thing on Home. Hold 1.5 seconds; the dark fill grows while she holds.
// A short tap sends nothing and says "Keep holding to send" above the button.
struct SosFab: View {
    static let size: CGFloat = 72
    var action: () -> Void

    @State private var tip = false
    @State private var tipTimer: Task<Void, Never>?

    var body: some View {
        HoldButton(voiceOverLabel: "Hold for SOS. Alerts need internet", action: action, onShortTap: showTip) { progress, _ in
            ZStack {
                Circle().fill(BeaconColors.red)
                Circle().fill(Color.black.opacity(0.28)).scaleEffect(progress)
                VStack(spacing: 0) {
                    Text("SOS").font(BeaconFonts.sora(17, weight: 700)).tracking(0.3)
                    Text("hold").font(BeaconFonts.inter(10, weight: 500)).opacity(0.9)
                }
                .foregroundStyle(.white)
            }
            .frame(width: Self.size, height: Self.size)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 4))
            .background(Circle().fill(BeaconColors.text).offset(y: PictureLook.step))
            .contentShape(Circle())
        }
        .overlay(alignment: .top) {
            if tip {
                Text("Keep holding to send").font(BeaconFonts.inter(12, weight: 500)).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(BeaconColors.text, in: Capsule())
                    .fixedSize()
                    .alignmentGuide(.top) { $0[.bottom] + 10 }
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
    }

    private func showTip() {
        tipTimer?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { tip = true }
        tipTimer = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if !Task.isCancelled { withAnimation { tip = false } }
        }
    }
}
