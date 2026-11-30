import SwiftUI

// The one dark bar at the bottom of Home (web/live "dockbar"): Help, People, SOS, Home, More.
// Help and More open a drawer over the bar; the open one's label is underlined.
// While she navigates it says how far is left and has End instead. SOS is the same button in the same place, so a
// hold isn't lost when the bar changes.
struct HomeBar: View {
    struct Guide: Equatable {
        var title: String          // "650 m", or where she is going when that isn't known
        var detail: String         // "8 min", or ""
        var voiceOver: String
        var arrived: Bool

        init(_ place: String, _ status: WalkGuide.Status?) {
            title = status?.left?.distance ?? place
            detail = status?.left?.minutes ?? ""
            voiceOver = status?.left.map { "\($0.distance), \($0.minutes) left to \(place)" } ?? [place, status?.message].compactMap { $0 }.joined(separator: ". ")
            arrived = status == .arrived
        }
    }

    static let height: CGFloat = 66
    static let sosRise: CGFloat = 20      // how far the SOS button stands above the bar

    var open: HomeDrawer?
    var pointAtSos = false                // a beacon://sos link brought her here: ring the button for a moment
    var onTab: (HomeDrawer) -> Void
    var onPeople: () -> Void
    var goingHome: Bool                   // a route is being worked out
    var onHome: () -> Void
    var onSos: () -> Void
    var guide: Guide? = nil
    var onEnd: () -> Void = {}

    var body: some View {
        HStack(spacing: 0) {
            if let guide { walking(guide) } else { tabs }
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

    @ViewBuilder
    private var tabs: some View {
        tab("Help", "lifepreserver", on: open == .help, hint: "Places to get help, I'm OK and the police") { onTab(.help) }
        tab("People", "person.2", hint: "Your link and who gets your SOS", onPeople)
        Color.clear.frame(maxWidth: .infinity).accessibilityHidden(true)   // SOS stands here
        tab("Home", "house", hint: "Shows the safe way back to where you're staying", onHome).disabled(goingHome)
        tab("More", "ellipsis", on: open == .more, hint: "Scan, where you're staying and more") { onTab(.more) }
    }

    // What is left on one side of SOS, End on the other, with room between so neither is hit by mistake.
    @ViewBuilder
    private func walking(_ guide: Guide) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(guide.title).beaconFont(guide.detail.isEmpty ? .label : .heading).lineLimit(guide.detail.isEmpty ? 2 : 1)
            if !guide.detail.isEmpty { Text(guide.detail).beaconFont(.label).lineLimit(1).opacity(0.82) }
        }
        .monospacedDigit().minimumScaleFactor(0.8)
        .foregroundStyle(.white)
        .padding(.leading, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(guide.voiceOver)
        .accessibilityAddTraits(.updatesFrequently)
        Color.clear.frame(width: SosFab.size + 24).accessibilityHidden(true)   // SOS stands here
        Button(action: onEnd) {
            Text(guide.arrived ? "Done" : "End").beaconFont(.label).foregroundStyle(BeaconColors.text).lineLimit(1)
                .padding(.horizontal, 18).frame(minHeight: BeaconSize.minTap)
                .background(.white, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.trailing, 6)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityHint("Ends the walk, and its alert if you're late")
        .accessibilityShowsLargeContentViewer { Text(guide.arrived ? "Done" : "End") }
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
