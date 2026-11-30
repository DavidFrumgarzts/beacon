import SwiftUI

// The sheet for one area (Figma "City 02"): its name, where the information comes from and how far it is,
// then why, when, and the sources she can open. When no source has a quote, the links and the licence open when she
// taps "Sources". A quote always stays in view (it can say more than "why" does), and so do all the sources when
// there is no "why".
struct AreaSheet: View {
    var area: AvoidArea
    var here: GeoPoint?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 12) {
                    IconTile(systemName: "exclamationmark.triangle", tint: tint, background: area.careful ? BeaconColors.amberTint : BeaconColors.redTint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(area.name).style(.title).fixedSize(horizontal: false, vertical: true)
                        Text(subtitle).style(.small).monospacedDigit()
                    }
                }

                WhiteCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        if !area.why.isEmpty { field("Why") { Text(area.why).style(.body).fixedSize(horizontal: false, vertical: true) } }
                        if !area.why.isEmpty { Rectangle().fill(BeaconColors.border).frame(height: PictureLook.outline) }
                        field("When") { Text(area.hoursText).style(.body) }
                        if !area.sources.isEmpty {
                            Rectangle().fill(BeaconColors.border).frame(height: PictureLook.outline)
                            let label = area.sources.count == 1 ? "Source" : "Sources"
                            if area.why.isEmpty || area.sources.contains(where: { !$0.quote.isEmpty }) {
                                field(label) { sources }
                            } else {
                                WithDetails(about: label, tapRow: true) { Text(label).style(.label) } details: { sources }
                            }
                        }
                    }
                }

                if let note {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(BeaconColors.green).accessibilityHidden(true)
                        Text(note).style(.small).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, BeaconSpacing.sheet).padding(.top, 24).padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var tint: Color { area.careful ? BeaconColors.amber : BeaconColors.red }

    // "Police data · 900 m from you"
    private var subtitle: String {
        let origin = area.isPolice ? "Police data · \(area.period)" : area.careful ? "Careful" : area.origin
        guard let here else { return origin }
        let m = Int(Hotspots.metresTo([here.lat, here.lng], area))
        return origin + (m == 0 ? " · You're in it" : " · \(NearbyFeed.distance(m)) from you")
    }

    // What Beacon does about it, in one line.
    private var note: String? {
        if area.careful { return nil }
        return "Safe walks go around it when they can. Your people get an alert if you walk into it."
    }

    private func field(_ label: String, @ViewBuilder _ value: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).style(.small)
            value()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(area.sources.enumerated()), id: \.offset) { _, s in source(s) }
            if !area.licence.isEmpty { Text(area.licence).style(.small) }
        }
    }

    @ViewBuilder private func source(_ s: AvoidArea.Source) -> some View {
        let name = s.site.isEmpty ? CrimeData.sourceName(s.url) : s.site
        VStack(alignment: .leading, spacing: 2) {
            if let url = URL(string: s.url), url.scheme?.hasPrefix("http") == true {
                Link(destination: url) { Text(name).style(.body, color: BeaconColors.primary).multilineTextAlignment(.leading) }
            } else {
                Text(name).style(.body)
            }
            if !s.quote.isEmpty { Text("“\(s.quote)”").style(.small).lineLimit(3) }
        }
    }
}
