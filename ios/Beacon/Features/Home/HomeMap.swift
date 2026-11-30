import MapKit
import SwiftUI

// The real street map on Home (Apple Maps), with the pack's zones drawn on it (green / yellow / red),
// the places to get help as badges, and a green dot where you are. Zones and places are drawn by
// Beacon from the saved pack, so they still show when the street tiles are not loaded.
// Apple's own places (shops, restaurants, hotels, sights, stations) show with their names; tapping one, or one
// of Beacon's badges, asks for the walk there (`onPlace`).
struct HomeMap: View {
    var pack: SafetyPack
    var you: GeoPoint?
    var topCovered: CGFloat = 0         // the Ask bar (and anything under it) and the Dynamic Island: the map runs under them
    var bottomCovered: CGFloat          // height hidden by the bar, the card over it and the home indicator, so "you" stay in view
    var shown: SafePlace? = nil         // a place to get help she asked to see: ringed in yellow, in view together with her
    var onPlace: (String, GeoPoint) -> Void = { _, _ in }   // she tapped a named place on the map
    @State private var camera: MapCameraPosition = .automatic
    @State private var tapped: MapFeature?   // Apple's place under her finger; handled and cleared at once
    @State private var followed = false
    @State private var mapTurn: Double = 0    // how far she turned the map from north-up; the arrow turns back by as much
    @EnvironmentObject private var location: LocationService // the compass, for the arrow
    @EnvironmentObject private var city: CityService   // Any city: researched areas, police data, the safe walk

    var body: some View {
        Map(position: $camera, selection: $tapped) {
            ForEach(Array(pack.zones.enumerated()), id: \.offset) { _, zone in
                MapPolygon(coordinates: zone.polygon.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) })
                    .foregroundStyle(color(zone.level).opacity(0.18))
                    .stroke(color(zone.level), lineWidth: 2)
            }
            ForEach(Array(pack.zones.filter { $0.level != .safer }.enumerated()), id: \.offset) { _, zone in
                Annotation("", coordinate: center(of: zone)) {
                    Button { city.selected = AvoidArea(zone: zone) } label: { ZonePill(zone: zone) }.buttonStyle(.plain).accessibilityHint("Shows why")
                }
            }
            CityMapLayer(researched: city.researched, police: city.policeShown(here: you), walk: city.walk) { city.selected = $0 }
            ForEach(Array(helpPlaces.enumerated()), id: \.offset) { _, place in
                Annotation(place.name, coordinate: CLLocationCoordinate2D(latitude: place.lat, longitude: place.lng)) {
                    Button { onPlace(place.name, place.point) } label: { PlaceBadge(kind: place.kind, size: 28) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(place.name), \(place.kind)")
                        .accessibilityHint("Shows the walk there")
                }
            }
            if let shown {
                Annotation("", coordinate: CLLocationCoordinate2D(latitude: shown.lat, longitude: shown.lng)) {
                    Circle().stroke(BeaconColors.yellow, lineWidth: 4).frame(width: 48, height: 48).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            if let you {
                Annotation("You", coordinate: CLLocationCoordinate2D(latitude: you.lat, longitude: you.lng)) { YouArrow(heading: location.heading.map { $0 - mapTurn }).accessibilityLabel("Your location") }
            }
        }
        .onMapCameraChange(frequency: .continuous) { mapTurn = $0.camera.heading }
        .mapStyle(.standard(pointsOfInterest: .all))
        .mapFeatureSelectionDisabled { $0.kind != .pointOfInterest }   // not cities, rivers or hills
        .onChange(of: tapped) {
            guard let place = tapped else { return }
            tapped = nil
            if let name = Destination.tappedName(place.title) { onPlace(name, GeoPoint(lat: place.coordinate.latitude, lng: place.coordinate.longitude)) }
        }
        .safeAreaPadding(.top, topCovered)
        .safeAreaPadding(.bottom, bottomCovered)
        .onAppear { if let walk = city.walk { show(walk.path + walk.shortest) } else { recenter() } }
        .onChange(of: you) { if !followed { recenter() } }
        .onChange(of: city.walk) { if let walk = city.walk { show(walk.path + walk.shortest) } }
        .onChange(of: shown) { if let shown { show([[shown.lat, shown.lng]] + (you.map { [[$0.lat, $0.lng]] } ?? []), room: 1.7) } }
    }

    // The pack's places, and the closest few of each kind from OpenStreetMap.
    private var helpPlaces: [SafePlace] {
        CityPlaces.helpNear(pack: pack.safePlaces, found: CityPlaces.nearestPerKind(city.places.filter(\.open24h), at: you, n: 4), at: you)
    }

    // Starts on the pack's area; jumps to you once, the first time GPS answers. After that the map is hers to move.
    private func recenter() {
        let lats = pack.zones.flatMap { $0.polygon.map { $0[0] } } + pack.safePlaces.map(\.lat)
        let lngs = pack.zones.flatMap { $0.polygon.map { $0[1] } } + pack.safePlaces.map(\.lng)
        var center = CLLocationCoordinate2D(latitude: ((lats.min() ?? 0) + (lats.max() ?? 0)) / 2, longitude: ((lngs.min() ?? 0) + (lngs.max() ?? 0)) / 2)
        if let you { center = CLLocationCoordinate2D(latitude: you.lat, longitude: you.lng); followed = true }
        camera = .region(MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: 0.011, longitudeDelta: 0.011)))
    }

    // Fits the whole walk (or her and a place she asked to see) on screen.
    private func show(_ path: [[Double]], room: Double = 1.2) {
        let lats = path.map { $0[0] }, lngs = path.map { $0[1] }
        guard let s = lats.min(), let n = lats.max(), let w = lngs.min(), let e = lngs.max() else { return }
        followed = true
        camera = .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: (s + n) / 2, longitude: (w + e) / 2),
                                            span: MKCoordinateSpan(latitudeDelta: max(0.003, (n - s) * room), longitudeDelta: max(0.003, (e - w) * room))))
    }

    private func center(of zone: SafetyZone) -> CLLocationCoordinate2D {
        let n = Double(max(1, zone.polygon.count))
        return CLLocationCoordinate2D(latitude: zone.polygon.map { $0[0] }.reduce(0, +) / n, longitude: zone.polygon.map { $0[1] }.reduce(0, +) / n)
    }

    private func color(_ level: ZoneLevel) -> Color {
        switch level { case .safer: BeaconColors.green; case .careful: BeaconColors.yellow; case .avoid: BeaconColors.red }
    }
}

// A small white pill on the map: a colored dot and "R. dos Inválidos · after 11pm".
private struct ZonePill: View {
    var zone: SafetyZone

    var body: some View {
        let hours = zone.riskyFromHour == 0 && zone.riskyToHour == 24 ? "" : " · after \(NearbyFeed.clock(zone.riskyFromHour))"
        HStack(spacing: 6) {
            Circle().fill(zone.level == .avoid ? BeaconColors.red : BeaconColors.yellow).frame(width: 8, height: 8)
            Text(zone.name.replacingOccurrences(of: "Rua ", with: "R. ") + hours).beaconFont(.inter(11, 600, .caption2)).foregroundStyle(BeaconColors.text)
        }
        .padding(.horizontal, 8).padding(.vertical, 5).background(.white).clipShape(Capsule()).shadow(color: .black.opacity(0.15), radius: 2, y: 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(zone.level == .avoid ? "Red zone" : "Careful zone"): \(zone.name)\(hours)")
    }
}

// The badge for a place to get help: Beacon's own police and hospital pictures, a plain pin for the rest.
struct PlaceBadge: View {
    var kind: String
    var size: CGFloat

    var body: some View {
        switch kind.lowercased() {
        case "police": Image("landmark_police").resizable().frame(width: size, height: size)
        case "hospital": Image("landmark_hospital").resizable().frame(width: size, height: size)
        default:
            Image(systemName: "mappin").font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white).frame(width: size, height: size)
                .background(BeaconColors.green).clipShape(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).stroke(.white, lineWidth: 2))
        }
    }
}

// You on the map: a green circle with a white arrow that points where the phone points (up until the compass
// answers), as on the website and in a maps app. Never a plain dot.
private struct YouArrow: View {
    var heading: Double?
    var body: some View {
        ZStack {
            Circle().fill(BeaconColors.green).frame(width: 34, height: 34)
                .overlay(Circle().stroke(.white, lineWidth: 2))
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            ArrowShape().stroke(.white, style: StrokeStyle(lineWidth: 2.4, lineJoin: .round))
                .frame(width: 34, height: 34)
                .rotationEffect(.degrees(heading ?? 0))
                .animation(.linear(duration: 0.2), value: heading)
        }
    }
}
// The website's arrow path (34 x 34): tip at the top, a notch at the back.
private struct ArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        let k = rect.width / 34
        var p = Path()
        p.move(to: CGPoint(x: 17 * k, y: 8.5 * k)); p.addLine(to: CGPoint(x: 24 * k, y: 25 * k))
        p.addLine(to: CGPoint(x: 17 * k, y: 21 * k)); p.addLine(to: CGPoint(x: 10 * k, y: 25 * k)); p.closeSubpath()
        return p
    }
}
