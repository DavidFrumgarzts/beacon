import SwiftUI

// Setup's last screen, as on the website (`ready()` in web/live/js/onboard.js): the city picture on an amber
// tint, "Getting <city> ready", and one white outlined box of rows that tick off as things are saved.
// In the saved pack's city (Rio) the rows are the pack. Anywhere else they are the city she's in, its emergency
// numbers, and only what is really saved for it (Logic/LocalHelp.swift, the same as Home). Words: ReadyPage.
// A row's description (`about`) opens when she taps the row. Numbers, names of areas and "None saved yet" never hide.
struct GetReadyStep: View {
    var onDone: () -> Void
    @EnvironmentObject private var packs: PackStore
    @EnvironmentObject private var location: LocationService
    @EnvironmentObject private var city: CityService
    @Environment(\.dynamicTypeSize) private var textSize

    private enum Mark { case done, working, none }

    private struct Row: Identifiable {
        var icon: String
        var tint: Color = BeaconColors.primary
        var tile: Color = BeaconColors.primaryTint
        var title: String
        var detail: String?            // always in view
        var about: String?             // a description: opens when she taps the row
        var mark: Mark
        var id: String { icon }        // not the title: its count changes, and an open description would close
    }

    var body: some View {
        let help = city.help(packs.pack, at: location.lastFix?.point)
        let name = help.pack.city
        let off = location.status == .denied || location.status == .restricted
        PicturePage(tint: ReadyPage.tint, imageName: ReadyPage.imageName, description: ReadyPage.description) {
            PictureHeadline(text: ReadyPage.title(city: name))
            if name.isEmpty {
                Text(off ? ReadyPage.locationOff : "Finding where you are…").style(IntroLook.line).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
            VStack(alignment: .leading, spacing: 10) {
                let rows = help.inPackCity ? packRows(help.pack) : localRows(help)
                let anyAbout = rows.contains { $0.about != nil }
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if index > 0 { Rectangle().fill(BeaconColors.text).frame(height: PictureLook.outline) }
                        item(row, besideAbout: anyAbout).padding(.leading, 14).padding(.trailing, anyAbout ? 4 : 14)
                    }
                }
                .pictureBox(BeaconRadius.card)
                PrimaryButton(label: ReadyPage.button(city: name), action: onDone)
            }
            .padding(.top, 20)
        }
        .onAppear { location.start(for: "setup"); findCity() }
        .onDisappear { location.stop(for: "setup") }
        .onChange(of: location.lastFix) { findCity() }
    }

    // `besideAbout`: another row has an ⓘ, so this one leaves its space free and the ticks line up
    // (not with very large text, which needs the space).
    @ViewBuilder private func item(_ row: Row, besideAbout: Bool) -> some View {
        if let about = row.about {
            WithDetails(about: row.title, tapRow: true) {
                // The button's own value is "Open" or "Closed", so "Done" is part of what is read out.
                line(row).accessibilityElement(children: .ignore).accessibilityLabel(spoken(row))
            } details: {
                DetailsText(text: about).padding(.leading, 48).padding(.bottom, 10)
            }
        } else {
            line(row).accessibilityElement(children: .combine).accessibilityValue(said(row.mark))
                .padding(.trailing, besideAbout && !textSize.isAccessibilitySize ? BeaconSize.minTap + 4 : 0)
        }
    }

    private func line(_ row: Row) -> some View {
        HStack(spacing: 12) {
            IconTile(systemName: row.icon, tint: row.tint, background: row.tile, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).style(.label).fixedSize(horizontal: false, vertical: true)
                if let detail = row.detail { Text(detail).style(.small).monospacedDigit().fixedSize(horizontal: false, vertical: true) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            switch row.mark {
            case .done:
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 20, height: 20).background(BeaconColors.green, in: Circle())
            case .working: ProgressView().controlSize(.small).tint(BeaconColors.primary).frame(width: 20, height: 20)
            case .none: EmptyView()
            }
        }
        .padding(.vertical, 10)
    }

    private func said(_ mark: Mark) -> String {
        switch mark {
        case .done: "Done"
        case .working: "Working on it"
        case .none: ""
        }
    }

    private func spoken(_ row: Row) -> String {
        [row.title, row.detail ?? "", said(row.mark)].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func packRows(_ pack: SafetyPack) -> [Row] {
        let risky = pack.zones.filter { $0.level != .safer }
        return [
            Row(icon: "exclamationmark.triangle", tint: BeaconColors.red, tile: BeaconColors.redTint, title: "\(risky.count) red \(risky.count == 1 ? "zone" : "zones") mapped", detail: risky.map(\.name).joined(separator: ", "), mark: .done),
            Row(icon: "mappin.circle", title: "\(pack.safePlaces.count) places to get help saved", about: "Police, hospitals, pharmacies", mark: .done),
            Row(icon: "book", tint: BeaconColors.amber, tile: BeaconColors.amberTint, title: "\(pack.city) safety pack", detail: "Police \(pack.police), ambulance \(pack.ambulance), embassy, key phrases", mark: .done),
        ]
    }

    // Beacon is still looking while the areas are being read, or while it waits for where she is.
    private func localRows(_ help: LocalHelp) -> [Row] {
        let areas = city.researched.count, places = help.pack.safePlaces.count
        let looking: Mark = city.researching || (location.allowed && location.lastFix == nil) ? .working : .none
        return [
            Row(icon: "exclamationmark.triangle", tint: BeaconColors.red, tile: BeaconColors.redTint,
                title: areas == 0 ? "Areas to avoid at night" : "\(areas) \(areas == 1 ? "area" : "areas") to avoid at night",
                detail: areas == 0 ? "None saved yet" : nil, about: areas == 0 ? nil : "Saved from travel advice and reports", mark: areas == 0 ? looking : .done),
            Row(icon: "mappin.circle", title: places == 0 ? "Places to get help" : "\(places) \(places == 1 ? "place" : "places") to get help saved",
                detail: places == 0 ? "None saved yet" : nil, about: places == 0 ? nil : "Police, hospitals, pharmacies", mark: places == 0 ? looking : .done),
            Row(icon: "phone", tint: BeaconColors.amber, tile: BeaconColors.amberTint, title: "Emergency numbers",
                detail: help.numbers.known ? "Police \(help.numbers.police), ambulance \(help.numbers.ambulance)" : "112 works from most mobile phones; this country's own numbers aren't saved.",
                mark: help.numbers.known ? .done : .none),
        ]
    }

    // The same lookup Home does, so the city, its numbers and its places fill in here.
    private func findCity() {
        let online = AppServices.shared.network.isOnline
        city.scanStay(here: location.lastFix?.point, online: online)
        if let here = location.lastFix?.point { city.arrive(at: here, online: online) }
    }
}
