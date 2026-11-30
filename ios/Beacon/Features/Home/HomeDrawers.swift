import SwiftUI

// The cards that sit just above Home's bar (web/live "drawer"): Help near you, More, and the card for
// what the map is showing. Only one at a time; HomeScreen decides which.

// The warm outlined card with a title and a close button. Taller than `maxHeight`, its content scrolls.
struct HomeDrawerCard<Content: View>: View {
    var title: String
    var maxHeight: CGFloat
    var onClose: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        FitScroll(maxHeight: maxHeight) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(title).style(.heading).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(BeaconColors.textMuted)
                            .frame(width: BeaconSize.minTap, height: 36).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).padding(.trailing, -10).accessibilityLabel("Close")
                }
                content()
            }
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 16)
        }
        .pictureBox(26, fill: BeaconColors.background)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

// As tall as its content, up to `maxHeight`; only past that does it scroll (large text, a long route).
struct FitScroll<Content: View>: View {
    var maxHeight: CGFloat
    @ViewBuilder var content: () -> Content
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            content().onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { height = $0 })
        }
        .scrollIndicators(.hidden)
        .scrollDisabled(height <= maxHeight)
        .frame(height: height == 0 ? nil : min(height, maxHeight))
    }
}

// "Help near you": the nearest open place to get help (tap = show it on the map), then I'm OK and Police.
struct HelpDrawer: View {
    var place: SafePlacePicker.Pick?
    var knowsWhere: Bool
    var police: String
    var pointAtOk = false          // a beacon://ok link brought her here: ring the button for a moment
    var onPlace: () -> Void
    var onImOk: () -> Void
    var onPolice: () -> Void

    var body: some View {
        if let place {
            Button(action: onPlace) { PlaceLines(pick: place).padding(14) }
                .buttonStyle(PictureButtonStyle())
                .accessibilityElement(children: .combine)
                .accessibilityHint("Shows it on the map")
        } else {
            Text(knowsWhere ? "No open place to get help is saved nearby." : "Places to get help show up once Beacon knows where you are.")
                .style(.small).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                .pictureBox(BeaconRadius.card)
        }
        HStack(spacing: BeaconSpacing.cards) {
            quick("I'm OK", "checkmark", BeaconColors.green, hint: "Texts your contacts that you're OK", onImOk)
                .overlay(RoundedRectangle(cornerRadius: BeaconRadius.button + 5, style: .continuous).stroke(BeaconColors.green, lineWidth: 3)
                    .padding(-5).padding(.bottom, PictureLook.step).opacity(pointAtOk ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true))
            quick("Police \(police)", "phone", BeaconColors.red, hint: "Calls the police on \(police)", onPolice)
        }
    }

    private func quick(_ label: String, _ icon: String, _ tint: Color, hint: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(tint).accessibilityHidden(true)
                Text(label).style(.label).lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
            }
            .frame(maxWidth: .infinity, minHeight: BeaconSize.quickAction)
        }
        .buttonStyle(PictureButtonStyle(radius: BeaconRadius.button))
        .accessibilityHint(hint)
    }
}

// The badge, "17ª DP · 250 m" and "Police · open 24 hours".
struct PlaceLines: View {
    var pick: SafePlacePicker.Pick

    var body: some View {
        HStack(spacing: 12) {
            PlaceBadge(kind: pick.place.kind, size: 30).frame(width: 44, height: 44).background(BeaconColors.surfaceAlt)
                .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.smallTile, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(HomeMenu.placeTitle(pick)).style(.label).lineLimit(2).monospacedDigit()
                Text(HomeMenu.placeDetail(pick)).style(.small)
            }
            Spacer(minLength: 0)
        }
    }
}

// "More": one line each (HomeMenu.more decides what is listed).
struct MoreDrawer: View {
    var items: [HomeMenu.Item]
    var busy: Bool                 // a safe walk is being worked out
    var hotelNote: String?         // her saved hotel's summary, under its name
    var onPick: (HomeMenu.Row) -> Void

    var body: some View {
        ForEach(items) { item in
            Button { onPick(item.row) } label: {
                HStack(spacing: 10) {
                    if item.row == .safeWalk, busy { ProgressView().controlSize(.small).tint(BeaconColors.primary) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.label).style(.label).lineLimit(1).minimumScaleFactor(0.7)
                        if item.row == .hotel, let hotelNote { Text(hotelNote).style(.small).lineLimit(2) }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(minHeight: BeaconSize.minTap)
            }
            .buttonStyle(PictureButtonStyle())
            .disabled(item.row == .safeWalk && busy)
            .accessibilityHint(Self.hint(item.row))
        }
    }

    static func hint(_ row: HomeMenu.Row) -> String {
        switch row {
        case .safeWalk: "Walk to a place around the areas to avoid"
        case .hotel: "Opens Check your hotel"
        case .scams: "Scams travelers report in this city"
        case .ai: "Where Beacon's AI runs, and its last answers"
        case .contacts: "Change who gets your SOS"
        }
    }
}

// The card for a place she asked to see on the map, with what the picker said about it.
struct ShownPlaceCard: View {
    var pick: SafePlacePicker.Pick
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                PlaceLines(pick: pick)
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(BeaconColors.textMuted)
                        .frame(width: BeaconSize.minTap, height: BeaconSize.minTap).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Close")
            }
            let extra = HomeMenu.placeExtra(pick)
            if !extra.isEmpty { Text(extra).style(.small, color: BeaconColors.text).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 10)
        .pictureBox(BeaconRadius.card)
    }
}

// While a safe walk is being worked out: "Finding the streets…".
struct PlanningCard: View {
    var text: String

    var body: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small).tint(BeaconColors.primary)
            Text(text).style(.label).lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(14)
        .pictureBox(BeaconRadius.card)
        .accessibilityElement(children: .combine)
    }
}
