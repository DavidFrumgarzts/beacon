import MapKit
import SwiftUI

// "Where to?" for the safe walk (Figma "City 03"): search any place (Apple Maps search, free), her hotel, and
// the nearest places to get help. Picking one closes the sheet and draws the walk on Home's map.
struct SafeWalkPicker: View {
    var here: GeoPoint?
    var packPlaces: [SafePlace]
    var onPick: (CityService.Place) -> Void

    @EnvironmentObject private var city: CityService
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [CityService.Place] = []
    @State private var searching = false
    @State private var settingHotel = false
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(BeaconColors.text)
                        .frame(width: BeaconSize.minTap, height: BeaconSize.minTap, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Close")

                Text(settingHotel ? "Your hotel" : "Safe walk").style(.title).accessibilityAddTraits(.isHeader)

                searchField

                if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    section(settingHotel ? "Pick your hotel" : "Results") {
                        if results.isEmpty {
                            Text(searching ? "Searching…" : "Nothing found nearby.").style(.small).padding(16)
                        } else {
                            rows(results.map { ($0, "mappin", BeaconColors.primary, BeaconColors.primaryTint) }) { pick($0) }
                        }
                    }
                } else {
                    section("Saved") {
                        if let hotel = city.hotel {
                            let away = here.map { " · " + NearbyFeed.distance(Int($0.meters(to: hotel.point))) } ?? ""
                            rows([(CityService.Place(name: hotel.name, lat: hotel.lat, lng: hotel.lng, detail: "Your hotel" + away), "bed.double", BeaconColors.primary, BeaconColors.primaryTint)]) { onPick($0) }
                                .contextMenu { Button("Change your hotel") { startHotel() } }
                        } else {
                            Button(action: startHotel) {
                                PlaceRow(name: "Add your hotel", detail: "So you can walk back to it", icon: "bed.double", tint: BeaconColors.primary, back: BeaconColors.primaryTint)
                            }.buttonStyle(.plain)
                        }
                    }
                    if !helpPlaces.isEmpty {
                        section("Places to get help") {
                            rows(helpPlaces.map { p, kind in
                                (p, icon(kind), kind == "hospital" ? BeaconColors.red : kind == "pharmacy" ? BeaconColors.green : BeaconColors.primary,
                                 kind == "hospital" ? BeaconColors.redTint : kind == "pharmacy" ? BeaconColors.greenTint : BeaconColors.primaryTint)
                            }) { onPick($0) }
                        }
                    }
                    Text("Routes go around areas to avoid and red zones when they can, on busier, lit streets. Beacon says so when a route has to pass one.").style(.small)
                }
            }
            .padding(.horizontal, BeaconSpacing.sheet).padding(.top, 8).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .task(id: query) {
            // A short pause so each letter doesn't start a search.
            try? await Task.sleep(nanoseconds: 350_000_000)
            await search()
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(BeaconColors.textMuted).accessibilityHidden(true)
            TextField(settingHotel ? "Search your hotel" : "Search a place or address", text: $query)
                .beaconFont(.body).foregroundStyle(BeaconColors.text).focused($focused).submitLabel(.search).autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(BeaconColors.textMuted) }
                    .buttonStyle(.plain).accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 16).frame(minHeight: 52)
        .background(BeaconColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.field, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: BeaconRadius.field, style: .continuous).stroke(BeaconColors.border, lineWidth: 1))
    }

    private func startHotel() { settingHotel = true; query = ""; focused = true }

    private func pick(_ place: CityService.Place) {
        if settingHotel {
            city.pickHotel(CityService.Place(name: place.name, lat: place.lat, lng: place.lng, detail: "Your hotel"))
            settingHotel = false; query = ""; focused = false
        } else {
            onPick(place)
        }
    }

    // The nearest open places to get help: the pack's own, then OpenStreetMap's, one pin per real place.
    private var helpPlaces: [(CityService.Place, String)] {
        guard let here else { return [] }
        let all = CityPlaces.oneEach(packPlaces + city.places).filter { $0.open24h && here.meters(to: $0.point) < 5000 }
        return CityPlaces.nearestPerKind(all, at: here, n: 2).sorted { here.meters(to: $0.point) < here.meters(to: $1.point) }.prefix(5).map { p in
            (CityService.Place(name: p.name, lat: p.lat, lng: p.lng, detail: "\(NearbyFeed.distance(Int(here.meters(to: p.point)))) · open 24 hours"), p.kind)
        }
    }

    private func icon(_ kind: String) -> String {
        kind == "police" ? "shield" : kind == "hospital" ? "cross" : kind == "pharmacy" ? "cross.vial" : "mappin"
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { results = []; return }
        searching = true; defer { searching = false }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = q
        if let here { request.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 20_000, longitudinalMeters: 20_000) }
        guard let response = try? await MKLocalSearch(request: request).start() else { results = []; return }
        results = response.mapItems.prefix(8).compactMap { item in
            let c: CLLocationCoordinate2D
            if #available(iOS 26.0, *) { c = item.location.coordinate } else { c = item.placemark.coordinate }
            let p = GeoPoint(lat: c.latitude, lng: c.longitude)
            return CityService.Place(name: item.name ?? q, lat: p.lat, lng: p.lng, detail: here.map { NearbyFeed.distance(Int($0.meters(to: p))) } ?? "")
        }
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).style(.label, color: BeaconColors.textMuted).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0, content: content)
                .background(BeaconColors.surface).clipShape(RoundedRectangle(cornerRadius: BeaconRadius.card, style: .continuous))
        }
    }

    private func rows(_ items: [(CityService.Place, String, Color, Color)], action: @escaping (CityService.Place) -> Void) -> some View {
        ForEach(Array(items.enumerated()), id: \.offset) { i, item in
            Button { action(item.0) } label: {
                PlaceRow(name: item.0.name, detail: item.0.detail, icon: item.1, tint: item.2, back: item.3)
            }
            .buttonStyle(.plain)
            if i < items.count - 1 { Divider().overlay(BeaconColors.border).padding(.leading, 70) }
        }
    }
}

private struct PlaceRow: View {
    var name: String
    var detail: String
    var icon: String
    var tint: Color
    var back: Color

    var body: some View {
        HStack(spacing: 12) {
            IconTile(systemName: icon, tint: tint, background: back)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).style(.label).lineLimit(2)
                if !detail.isEmpty { Text(detail).style(.small).lineLimit(1).monospacedDigit() }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(BeaconColors.textMuted).accessibilityHidden(true)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
