import MapKit
import SwiftUI

// Everything Any city puts over Home's map (Figma "City 01" and "City 04"): the legend at the top, the
// "Safe walk" button just above the sheet, the route card while a walk is shown, and the two sheets (the area
// she tapped, and where to walk). HomeScreen adds it with one line: `.cityOverlay(...)`.
struct CityOverlay: ViewModifier {
    var here: GeoPoint?
    var bannerShown: Bool
    var bottomInset: CGFloat

    @EnvironmentObject private var city: CityService
    @EnvironmentObject private var packs: PackStore
    @EnvironmentObject private var location: LocationService

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                VStack(spacing: 0) {
                    if let walk = city.walk {
                        RouteCard(walk: walk) { city.endWalk() }.padding(.horizontal, 16)
                            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { city.routeCardHeight = $0 + 16 })
                    } else if !bannerShown, !legend.isEmpty {
                        MapLegend(items: legend).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
                    }
                    Spacer(minLength: 0)
                    if city.walk == nil {
                        SafeWalkButton(planning: city.planning) { city.choosingWalk = true }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.horizontal, 16).padding(.bottom, bottomInset + 12)
                    }
                }
                .padding(.top, bannerShown ? 96 : 8)
            }
            .onAppear { arrive() }
            .onChange(of: location.lastFix) { arrive() }
            // One sheet for both (two .sheet modifiers on one view can swallow each other).
            .sheet(item: sheet) { which in
                switch which {
                case .area(let area):
                    AreaSheet(area: area, here: here)
                        .presentationDetents([.medium, .large])
                        .presentationBackground(BeaconColors.background)
                        .presentationCornerRadius(BeaconRadius.sheet)
                case .walk:
                    SafeWalkPicker(here: here, packPlaces: packs.pack.safePlaces) { place in
                        city.choosingWalk = false
                        guard let here else { city.walkProblem = "Beacon doesn't know where you are yet. Allow location and try again."; return }
                        Task { await city.planWalk(from: here, to: place, packZones: packs.pack.zones, online: AppServices.shared.network.isOnline) }
                    }
                    .presentationBackground(BeaconColors.background)
                }
            }
            .alert("Safe walk", isPresented: Binding(get: { city.walkProblem != nil }, set: { if !$0 { city.walkProblem = nil } }),
                   actions: { Button("OK") { city.walkProblem = nil } }, message: { Text(city.walkProblem ?? "") })
    }

    private enum Sheet: Identifiable {
        case area(AvoidArea), walk
        var id: String { switch self { case .area(let a): "area-" + a.id; case .walk: "walk" } }
    }

    private var sheet: Binding<Sheet?> {
        Binding(get: { city.choosingWalk ? .walk : city.selected.map { .area($0) } },
                set: { if $0 == nil { city.choosingWalk = false; city.selected = nil } })
    }

    private func arrive() {
        guard let here = location.lastFix?.point else { return }
        city.arrive(at: here, online: AppServices.shared.network.isOnline)
    }

    // Only what is on the map now gets a legend entry.
    private var legend: [MapLegend.Item] {
        // The pack's zones count only in its own city (within 50 km), not when she is somewhere else.
        let zones = packs.pack.zones.filter { zone in here.map { ZoneChecker.distanceToZone($0, zone) < CityPlaces.far } ?? true }
        var items: [MapLegend.Item] = []
        if zones.contains(where: { $0.level == .avoid }) || !city.researchedNow(hour: Clock.hour).isEmpty { items.append(.avoid) }
        if zones.contains(where: { $0.level == .careful }) { items.append(.careful) }
        if !city.policeShown(here: here).isEmpty { items.append(.police) }
        return items
    }
}

extension View {
    func cityOverlay(here: GeoPoint?, bannerShown: Bool, bottomInset: CGFloat) -> some View {
        modifier(CityOverlay(here: here, bannerShown: bannerShown, bottomInset: bottomInset))
    }
}

// "Avoid at night · Careful · Police data": the small white legend at the top of the map.
struct MapLegend: View {
    enum Item: String { case avoid = "Avoid at night", careful = "Careful", police = "Police data" }
    var items: [Item]

    var body: some View {
        HStack(spacing: 12) {
            ForEach(items, id: \.self) { item in
                HStack(spacing: 6) {
                    swatch(item)
                    Text(item.rawValue).style(.small, color: BeaconColors.text).lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(BeaconColors.surface).clipShape(RoundedRectangle(cornerRadius: BeaconRadius.tile, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Map key: " + items.map(\.rawValue).joined(separator: ", "))
    }

    @ViewBuilder private func swatch(_ item: Item) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        switch item {
        case .avoid: shape.fill(BeaconColors.red.opacity(0.18)).overlay(shape.stroke(BeaconColors.red, lineWidth: 2)).frame(width: 14, height: 14)
        case .careful: shape.fill(BeaconColors.yellow.opacity(0.18)).overlay(shape.stroke(BeaconColors.yellow, lineWidth: 2)).frame(width: 14, height: 14)
        case .police: shape.fill(BeaconColors.red.opacity(0.12)).overlay(shape.stroke(BeaconColors.red, style: StrokeStyle(lineWidth: 2, dash: [3, 2]))).frame(width: 14, height: 14)
        }
    }
}

// The white "Safe walk" capsule on the map, the way into the walk picker.
struct SafeWalkButton: View {
    var planning: String?
    var action: () -> Void

    var body: some View {
        Button { if planning == nil { action() } } label: {
            HStack(spacing: 8) {
                if planning != nil { ProgressView().controlSize(.small).tint(BeaconColors.primary) }
                else { Image(systemName: "location").font(.system(size: 16, weight: .semibold)).accessibilityHidden(true) }
                Text(planning ?? "Safe walk").style(.label, color: BeaconColors.primary).lineLimit(1)
            }
            .foregroundStyle(BeaconColors.primary)
            .padding(.leading, 14).padding(.trailing, 16).frame(minHeight: BeaconSize.minTap)
            .background(BeaconColors.surface).clipShape(Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Walk to a place around the areas to avoid")
    }
}

// The card at the top of the map while a walk is shown (Figma "City 04"): time and distance, where to,
// what it goes around, and how to walk it.
struct RouteCard: View {
    var walk: CityService.Walk
    var onClose: () -> Void

    var body: some View {
        WhiteCard(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    IconTile(systemName: "location")
                    VStack(alignment: .leading, spacing: 2) {
                        if walk.way.isEmpty {
                            Text("\(walk.minutes) min · \(NearbyFeed.distance(walk.metres))").style(.heading).monospacedDigit()
                            Text("To \(walk.to.name)").style(.small).lineLimit(1)
                        } else {
                            Text("Walk to \(walk.to.name)").style(.heading).lineLimit(2)
                        }
                    }
                    Spacer(minLength: 0)
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(BeaconColors.textMuted)
                            .frame(width: BeaconSize.minTap, height: BeaconSize.minTap).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("End walk")
                }
                // A place she typed in Ask Beacon: the way in words, as on the website.
                if !walk.way.isEmpty { Text(walk.way).style(.small, color: BeaconColors.text).monospacedDigit().fixedSize(horizontal: false, vertical: true) }
                if walk.avoidedAreas > 0 {
                    line("checkmark", BeaconColors.green, "Goes around \(walk.avoidedAreas == 1 ? "an area" : "\(walk.avoidedAreas) areas") to avoid at night.")
                }
                if !walk.zoneLine.isEmpty {
                    line(walk.zoneLine.hasPrefix("Passes") ? "exclamationmark.triangle" : "checkmark", walk.zoneLine.hasPrefix("Passes") ? BeaconColors.amber : BeaconColors.green, walk.zoneLine)
                }
                if !walk.quietNote.isEmpty { line("moon", BeaconColors.amber, walk.quietNote) }
                if !walk.note.isEmpty { Text(walk.note).style(.small, color: BeaconColors.text).fixedSize(horizontal: false, vertical: true) }
                if !walk.shortest.isEmpty { Text(Destination.linesKey).style(.small).fixedSize(horizontal: false, vertical: true) }
                HStack {
                    if walk.way.isEmpty { InferenceBadge(ranOnDevice: walk.ranOnDevice, noAiLabel: "No AI: street list") }
                    Spacer(minLength: 8)
                    Button("Open in Apple Maps") { openInMaps() }
                        .beaconFont(.label).foregroundStyle(BeaconColors.primary).frame(minHeight: BeaconSize.minTap)
                        .accessibilityHint("Walking directions in Apple Maps. They don't know Beacon's areas to avoid")
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    // Apple Maps' own walking directions to the same place (its route doesn't know Beacon's areas).
    private func openInMaps() {
        let item: MKMapItem
        if #available(iOS 26.0, *) { item = MKMapItem(location: CLLocation(latitude: walk.to.lat, longitude: walk.to.lng), address: nil) }
        else { item = MKMapItem(placemark: MKPlacemark(coordinate: walk.to.point.coordinate)) }
        item.name = walk.to.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
    }

    private func line(_ icon: String, _ tint: Color, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(tint).accessibilityHidden(true)
            Text(text).style(.small, color: BeaconColors.text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
