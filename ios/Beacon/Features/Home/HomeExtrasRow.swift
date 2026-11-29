import SwiftUI

// One row on Home's sheet (Figma "iPhone · Home entry"): "Scams here" and "AI in Beacon", the same
// white buttons as I'm OK / Police. It also starts the city's scam lookup when Home shows and when
// the connection comes back, so the list is saved before she needs it offline.
struct HomeExtrasRow: View {
    var onOpen: (Route) -> Void

    @EnvironmentObject private var packs: PackStore
    @EnvironmentObject private var location: LocationService
    @ObservedObject private var network = AppServices.shared.network

    var body: some View {
        HStack(spacing: BeaconSpacing.cards) {
            button("Scams here", "exclamationmark.triangle", BeaconColors.amber, hint: "Scams travelers report in this city") { onOpen(.cityScams) }
            button("AI in Beacon", "cpu", BeaconColors.primary, hint: "Where Beacon's AI runs, and its last answers") { onOpen(.aiInBeacon) }
        }
        .task(id: network.isOnline) { await CityScamStore.shared.refresh(here: location.lastFix?.point, pack: packs.pack) }
    }

    private func button(_ label: String, _ icon: String, _ tint: Color, hint: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(tint).accessibilityHidden(true)
                Text(label).style(.label).lineLimit(1).minimumScaleFactor(0.7)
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
