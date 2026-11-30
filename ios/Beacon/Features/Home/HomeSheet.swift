import SwiftUI

// The sheet at the bottom of Home (Figma "07 Home"), top to bottom: Ask Beacon box, two ready-made
// questions, the nearest open place to get help, I'm OK + Police, and Hold for SOS.
struct HomeSheet: View {
    var pack: SafetyPack
    var contactNames: String
    var place: SafePlacePicker.Pick?
    var onAsk: (String) -> Void      // "" opens Ask Beacon empty; a ready-made question asks it right away
    var onPlace: () -> Void
    var onImOk: () -> Void
    var onPolice: () -> Void
    var onSos: () -> Void
    var onEditContacts: () -> Void
    var onFamily: (() -> Void)? = nil
    var onOpen: (Route) -> Void = { _ in }
    var hotel: HotelCardText? = nil    // "Traveling? Check your hotel", or her saved hotel (Features/Booking)
    var onHotel: () -> Void = {}
    var maxHeight: CGFloat = .infinity   // with very large text the sheet scrolls instead of covering the whole map

    var walking = false                  // a safe walk is on the map: only help and SOS stay, so its route has room

    var visit: DeepLinkInbox.Visit? = nil   // a link brought her here: scroll to its button and ring it for a moment

    @State private var pointing: DeepLink?
    @State private var pointed: UUID?
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        // The sheet is exactly as tall as its content; only when that is taller than maxHeight does it scroll.
        // (ViewThatFits picked the scrolling version on iOS 27 and stretched it, leaving an empty band on top.)
        ScrollViewReader { proxy in
            ScrollView {
                content.onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { contentHeight = $0 })
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(contentHeight <= maxHeight)
            .task(id: visit) {
                // Once per link, not again each time she comes back to Home.
                guard let visit, visit.id != pointed, visit.link == .sos || visit.link == .ok else { return }
                pointed = visit.id
                try? await Task.sleep(nanoseconds: 350_000_000) // once Home is back on screen
                withAnimation { proxy.scrollTo(visit.link, anchor: .bottom); pointing = visit.link }
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                withAnimation { pointing = nil }
            }
        }
        .frame(height: contentHeight == 0 ? nil : min(contentHeight, maxHeight))
        .background(BeaconColors.background.clipShape(UnevenRoundedRectangle(topLeadingRadius: BeaconRadius.sheet, topTrailingRadius: BeaconRadius.sheet, style: .continuous)).ignoresSafeArea(edges: .bottom))
    }

    private var content: some View {
        VStack(spacing: BeaconSpacing.stack) {
            Capsule().fill(BeaconColors.border).frame(width: 40, height: 5).accessibilityHidden(true)

            AskBox(icon: "arrow.right", iconLabel: "Ask Beacon", wholeBoxTaps: true, action: { onAsk("") }) {
                Text("Ask Beacon anything").style(.body, color: BeaconColors.textMuted)
            }

            if !walking { QuickPickChips(options: ["Is this area OK now?", "Where can I get help?"], onPick: onAsk).frame(maxWidth: .infinity, alignment: .leading) }

            if let place {
                Button(action: onPlace) {
                    WhiteCard(padding: 14) {
                        HStack(spacing: 12) {
                            PlaceBadge(kind: place.place.kind, size: 30).frame(width: 44, height: 44).background(BeaconColors.surfaceAlt).clipShape(RoundedRectangle(cornerRadius: BeaconRadius.smallTile, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(place.place.name) · \(NearbyFeed.distance(place.meters))").style(.label).lineLimit(2).monospacedDigit()
                                Text(place.place.open24h ? "Open 24 hours" : "Open now").style(.small)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Shows why this place")
            }

            if let hotel, !walking { HotelCard(text: hotel, action: onHotel) }

            HStack(spacing: BeaconSpacing.cards) {
                quick("I'm OK", "checkmark", BeaconColors.green, hint: "Texts your contacts that you're OK", onImOk)
                    .overlay(ring(.ok, BeaconColors.green, BeaconRadius.button)).id(DeepLink.ok)
                quick("Police \(pack.police)", "phone", BeaconColors.red, hint: "Calls the police on \(pack.police)", onPolice)
            }
            if !walking { HomeExtrasRow(onOpen: onOpen) }

            // SOS: the biggest thing on the sheet, and the only red one.
            HoldButton(label: "Hold for SOS · works with no signal", voiceOverLabel: "Hold for SOS. Works with no signal", action: onSos)
                .overlay(ring(.sos, BeaconColors.red, BeaconRadius.holdButton)).id(DeepLink.sos)

            // Who gets the SOS, with a way to change it.
            Button(action: onEditContacts) {
                HStack {
                    Text(contactNames.isEmpty ? "No one gets your SOS yet" : "Goes to \(contactNames)").style(.small).lineLimit(1)
                    Spacer()
                    Text(contactNames.isEmpty ? "Add" : "Edit").style(.small, color: BeaconColors.primary)
                }
                .frame(minHeight: BeaconSize.minTap)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(contactNames.isEmpty ? "Add who gets your SOS" : "Change who gets your SOS")

            // Family link, answers and alerts (Features/Family; Figma "Home with Family row").
            if let onFamily, !walking {
                Button(action: onFamily) {
                    HStack(spacing: 8) {
                        Image(systemName: "person.2").font(.system(size: 13, weight: .semibold)).foregroundStyle(BeaconColors.primary).accessibilityHidden(true)
                        Text("Family can ask how you are").style(.small).lineLimit(1)
                        Spacer()
                        Text("Open").style(.small, color: BeaconColors.primary)
                    }
                    .frame(minHeight: BeaconSize.minTap)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, -BeaconSpacing.stack)
                .accessibilityHint("Send the family link, see answers and alerts")
            }
        }
        .padding(.horizontal, BeaconSpacing.sheet).padding(.top, 12).padding(.bottom, 8)
    }

    // Shows which button the link is about. It only draws; she still taps or holds the button herself.
    private func ring(_ link: DeepLink, _ color: Color, _ radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius + 5, style: .continuous).stroke(color, lineWidth: 3).padding(-5)
            .opacity(pointing == link ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
    }

    private func quick(_ label: String, _ icon: String, _ tint: Color, hint: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(tint).accessibilityHidden(true)
                Text(label).style(.label).lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
            }
            .frame(maxWidth: .infinity, minHeight: BeaconSize.quickAction)
            .background(BeaconColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.button, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: BeaconRadius.button, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint(hint)
    }
}
