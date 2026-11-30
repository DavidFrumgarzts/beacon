import SwiftUI

// Last setup step (Figma "06 Ready offline"): what is saved on the phone for when there is no signal.
// In the saved pack's city (Rio) that is the whole pack. Anywhere else it shows the city she's in, its
// emergency numbers, and only what is really saved for it (Logic/LocalHelp.swift, the same as Home).
struct GetReadyStep: View {
    var onDone: () -> Void
    var onBack: () -> Void
    @EnvironmentObject private var packs: PackStore
    @EnvironmentObject private var location: LocationService
    @EnvironmentObject private var city: CityService
    @State private var ai = AiModels.onDevice

    var body: some View {
        let help = city.help(packs.pack, at: location.lastFix?.point)
        let name = help.pack.city
        StepLayout(step: .getReady, title: help.inPackCity ? "Getting \(name) ready for when you're offline" : "Getting \(name.isEmpty ? "your city" : name) ready",
                   button: name.isEmpty ? "Start exploring" : "Start exploring \(name)", onBack: onBack, onButton: onDone) {
            VStack(spacing: BeaconSpacing.cards) {
                if help.inPackCity { packRows(help.pack) } else { localRows(help) }
                FeatureRow(icon: "cpu", title: "AI for your iPhone", detail: ai.line, trailing: ai == .ready ? "Done" : ai.done ? "OK" : "…", trailingColor: ai == .ready ? BeaconColors.green : BeaconColors.primary)
            }
            // Figma "06": one bar under the list for how much is ready (the AI counts once it is no longer downloading).
            ReadyBar(fraction: ready(help))
            if ai != .ready {
                Text(ai == .simulator
                     ? "On a real iPhone with Apple Intelligence, answers are written on the phone and work with no signal. The map, red-zone warnings, the SOS and saved answers need no AI."
                     : "Beacon still works without it: the map, red-zone warnings, the SOS and saved answers need no AI. With a connection, answers are written in the cloud.").style(.small).fixedSize(horizontal: false, vertical: true)
            }
            if !help.inPackCity {
                Text("You can start now. Beacon keeps looking while you're online and saves what it finds.").style(.small).fixedSize(horizontal: false, vertical: true)
            } else if packs.isBundledDemo {
                Text("This is the pack that comes with the app. Packs for other cities arrive with the trip planner.").style(.small).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { ai = AiModels.onDevice; location.start(for: "setup"); findCity() }
        .onDisappear { location.stop(for: "setup") }
        .onChange(of: location.lastFix) { findCity() }
    }

    @ViewBuilder private func packRows(_ pack: SafetyPack) -> some View {
        let risky = pack.zones.filter { $0.level != .safer }
        FeatureRow(icon: "exclamationmark.triangle", tint: BeaconColors.red, tile: BeaconColors.redTint, title: "\(risky.count) red \(risky.count == 1 ? "zone" : "zones") mapped", detail: risky.map(\.name).joined(separator: ", "), trailing: "Done")
        FeatureRow(icon: "mappin.circle", title: "\(pack.safePlaces.count) places to get help saved", detail: "Police, hospitals, pharmacies", trailing: "Done")
        FeatureRow(icon: "book", tint: BeaconColors.amber, tile: BeaconColors.amberTint, title: "\(pack.city) safety pack", detail: "Police \(pack.police), ambulance \(pack.ambulance), embassy, key phrases", trailing: "Done")
    }

    @ViewBuilder private func localRows(_ help: LocalHelp) -> some View {
        let areas = city.researched.count, places = help.pack.safePlaces.count
        FeatureRow(icon: "exclamationmark.triangle", tint: BeaconColors.red, tile: BeaconColors.redTint,
                   title: areas == 0 ? "Areas to avoid at night" : "\(areas) \(areas == 1 ? "area" : "areas") to avoid at night",
                   detail: areas == 0 ? "None saved yet" : "Saved from travel advice and reports", trailing: areas == 0 ? nil : "Done")
        FeatureRow(icon: "mappin.circle", title: places == 0 ? "Places to get help" : "\(places) \(places == 1 ? "place" : "places") to get help saved",
                   detail: places == 0 ? "None saved yet" : "Police, hospitals, pharmacies", trailing: places == 0 ? nil : "Done")
        FeatureRow(icon: "phone", tint: BeaconColors.amber, tile: BeaconColors.amberTint, title: "Emergency numbers",
                   detail: help.numbers.known ? "Police \(help.numbers.police), ambulance \(help.numbers.ambulance)" : "112 works from most mobile phones; this country's own numbers aren't saved.",
                   trailing: help.numbers.known ? "Done" : nil)
    }

    private func ready(_ help: LocalHelp) -> CGFloat {
        let saved = help.inPackCity ? [true, true, true] : [!city.researched.isEmpty, !help.pack.safePlaces.isEmpty, help.numbers.known]
        return CGFloat((saved + [ai.done]).filter { $0 }.count) / 4
    }

    // The same lookup Home does, so the city, its numbers and its places fill in here.
    private func findCity() {
        if let here = location.lastFix?.point { city.arrive(at: here, online: AppServices.shared.network.isOnline) }
    }
}

// The thin bar under the list: blue for what is ready, the soft line color for the rest.
private struct ReadyBar: View {
    var fraction: CGFloat

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(BeaconColors.border)
                Capsule().fill(BeaconColors.primary).frame(width: geo.size.width * fraction)
            }
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityLabel(fraction >= 1 ? "Everything is ready" : "\(Int(fraction * 100)) percent ready")
    }
}
