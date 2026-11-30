import MapKit
import Observation
import SwiftUI

// Home while she looks at ANOTHER city (asked in Ask Beacon before booking a hotel there): the map on that city
// with its areas to avoid at night in red, and a card with "Back to you". Like `look` in web/live/js/app.js.
// The areas come from Services/CityLookup.swift; nothing here is saved.

// Which city Home is showing instead of where she is (nil = the normal Home). Ask Beacon sets it and closes;
// "Back to you" clears it.
@MainActor
@Observable
final class CityLookState {
    static let shared = CityLookState()
    var look: CityLook?
}

// The card at the top of Home: "Lisbon: 5 areas to avoid at night" and the way back to the normal map.
struct CityLookCard: View {
    var look: CityLook
    var onBack: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(AreaLookup.cardTitle(look)).style(.label).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                Text(AreaLookup.cardNote(look)).style(.small).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action: onBack) {
                Text("Back to you").style(.label, color: BeaconColors.primary).frame(minHeight: BeaconSize.minTap).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 10)
        .background(BeaconColors.surface).clipShape(RoundedRectangle(cornerRadius: BeaconRadius.card, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }
}

// Apple Maps on the city she asked about, its areas drawn in red. Tap an area for why and where it comes from.
struct CityLookMap: View {
    var look: CityLook
    var topCovered: CGFloat = 0
    var bottomCovered: CGFloat
    @State private var camera: MapCameraPosition = .automatic
    @State private var tapped: ResearchedArea?

    var body: some View {
        MapReader { proxy in
            Map(position: $camera) {
                ForEach(Array(look.areas.enumerated()), id: \.offset) { _, area in
                    MapPolygon(coordinates: area.ring.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) })
                        .foregroundStyle(BeaconColors.red.opacity(0.18))
                        .stroke(BeaconColors.red, lineWidth: 2)
                }
            }
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
            .onTapGesture(coordinateSpace: .local) { spot in
                // A finger is wider than a street corner: an area within about 24 points of the tap counts.
                guard let at = proxy.convert(spot, from: .local), let beside = proxy.convert(CGPoint(x: spot.x + 24, y: spot.y), from: .local) else { return }
                let here = GeoPoint(lat: at.latitude, lng: at.longitude)
                tapped = Self.area(at: here, within: here.meters(to: GeoPoint(lat: beside.latitude, lng: beside.longitude)), in: look.areas)
            }
        }
        .safeAreaPadding(.top, topCovered)
        .safeAreaPadding(.bottom, bottomCovered)
        .onAppear { show() }
        .onChange(of: look) { show() }
        .alert(tapped?.name ?? "", isPresented: .constant(tapped != nil), actions: { Button("OK") { tapped = nil } },
               message: { Text(tapped.map(AreaLookup.detail) ?? "") })
    }

    // All the areas in view with some room around them, never closer than a few streets; with no areas, the city.
    private func show() {
        let points = look.areas.flatMap(\.ring)
        guard let south = points.map({ $0[0] }).min(), let north = points.map({ $0[0] }).max(),
              let west = points.map({ $0[1] }).min(), let east = points.map({ $0[1] }).max() else {
            camera = .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: look.at.lat, longitude: look.at.lng), span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.12)))
            return
        }
        let center = CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: (west + east) / 2)
        camera = .region(MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: max(0.03, (north - south) * 1.5), longitudeDelta: max(0.03, (east - west) * 1.5))))
    }

    // The area the tap is inside, or else the nearest one whose edge is within `within` metres.
    static func area(at here: GeoPoint, within: Double, in areas: [ResearchedArea]) -> ResearchedArea? {
        if let inside = areas.first(where: { ZoneChecker.isInside(here, polygon: $0.ring) }) { return inside }
        let near = areas.map { area in (area, area.ring.map { here.meters(to: GeoPoint(lat: $0[0], lng: $0[1])) }.min() ?? .greatestFiniteMagnitude) }
        return near.filter { $0.1 <= within }.min { $0.1 < $1.1 }?.0
    }
}
