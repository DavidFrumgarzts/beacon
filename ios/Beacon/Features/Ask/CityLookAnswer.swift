import SwiftUI

// Ask Beacon's answer about ANOTHER city's areas to avoid ("Show me the dangerous areas in Lisbon"): the text
// and "Show Lisbon on the map". It comes from a lookup (Services/CityLookup.swift), not from an AI and not from
// the saved pack, so it carries no "On device" / "Cloud" badge and no "From your pack" line.
struct CityLookAnswer: View {
    var text: String
    var look: CityLook
    var onShow: () -> Void

    var body: some View {
        WhiteCard(padding: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(text).style(.body).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                Button(action: onShow) {
                    Text(AreaLookup.showLabel(look)).style(.label, color: BeaconColors.primary).frame(minHeight: BeaconSize.minTap).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// While the lookup runs: "Looking up areas to avoid in Lisbon. The first time for a city, this can take a minute…"
struct CityLookWaiting: View {
    var text: String

    var body: some View {
        Text(text).style(.body, color: BeaconColors.textMuted).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(BeaconColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.bubble, style: .continuous))
    }
}
