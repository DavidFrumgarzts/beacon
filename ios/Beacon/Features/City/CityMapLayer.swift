import MapKit
import SwiftUI

// What Any city adds to Home's Apple Maps map (Figma "City 01" and "City 04"): researched areas to avoid
// (red, like the pack's red zones), red zones from police data (light red with a dashed edge, one patch per
// cluster), the safe walk as a blue line, and where it ends. Each area has a small white label; tap it for why.
struct CityMapLayer: MapContent {
    var researched: [AvoidArea]
    var police: [AvoidArea]
    var walk: CityService.Walk?
    var navigating = false   // only the blue line to follow, and labels that don't open a sheet (it would cover SOS)
    var onArea: (AvoidArea) -> Void

    var body: some MapContent {
        ForEach(researched) { area in
            ForEach(Array(area.rings.enumerated()), id: \.offset) { _, ring in
                MapPolygon(coordinates: ring.map(\.coordinate)).foregroundStyle(BeaconColors.red.opacity(0.18)).stroke(BeaconColors.red, lineWidth: 2)
            }
        }
        ForEach(police) { zone in
            ForEach(Array(zone.rings.enumerated()), id: \.offset) { _, ring in
                MapPolygon(coordinates: ring.map(\.coordinate)).foregroundStyle(BeaconColors.red.opacity(0.12))
            }
            ForEach(Array(Hotspots.outline(zone).enumerated()), id: \.offset) { _, edge in
                MapPolyline(coordinates: edge.map(\.coordinate)).stroke(BeaconColors.red, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [6, 4]))
            }
        }
        if let walk {
            if walk.shortest.count > 1, !navigating {   // the shortest way, under the blue line; it may cross a red area
                MapPolyline(coordinates: walk.shortest.map(\.coordinate)).stroke(BeaconColors.textMuted, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round, dash: [2, 9]))
            }
            MapPolyline(coordinates: walk.path.map(\.coordinate)).stroke(BeaconColors.primary, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            Annotation(walk.to.name, coordinate: walk.to.point.coordinate) { WalkEndPin().accessibilityLabel("Walk ends at \(walk.to.name)") }
        }
        ForEach(researched + police) { area in
            Annotation("", coordinate: area.middle.coordinate) { AreaPill(area: area, dotOnly: walk != nil && area.isPolice, action: navigating ? nil : { onArea(area) }) }
        }
    }
}

extension Array where Element == Double {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: self[0], longitude: self[1]) }
}

extension GeoPoint {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lng) }
}

// The small white label on an area: a red dot and its name. A button that opens the area sheet, or only a label.
struct AreaPill: View {
    var name: String
    var color: Color = BeaconColors.red
    var voiceOver: String
    var action: (() -> Void)?   // nil = only a label

    var dotOnly = false   // during a walk, so the labels don't cover the route; still a button

    init(area: AvoidArea, dotOnly: Bool = false, action: (() -> Void)?) {
        self.dotOnly = dotOnly
        // Police zones with no street name all share one long name, which hides the zones around it: show the count.
        name = area.isPolice && !area.name.hasPrefix("Around ") ? "\(area.count) reports" : area.name.replacingOccurrences(of: "Rua ", with: "R. ")
        voiceOver = "\(area.isPolice ? "Red zone from police data" : "Area to avoid"): \(area.name)"
        self.action = action
    }

    init(name: String, color: Color, voiceOver: String, action: @escaping () -> Void) {
        self.name = name; self.color = color; self.voiceOver = voiceOver; self.action = action
    }

    var body: some View {
        if let action {
            Button(action: action) { label }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(voiceOver)
                .accessibilityHint("Shows why, when, and the source")
                .accessibilityAddTraits(.isButton)
        } else {
            label.accessibilityElement(children: .ignore).accessibilityLabel(voiceOver)
        }
    }

    private var label: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            if !dotOnly { Text(name).beaconFont(.inter(11, 600, .caption2)).foregroundStyle(BeaconColors.text).lineLimit(1) }
        }
        .padding(.horizontal, dotOnly ? 5 : 8).padding(.vertical, 5).background(.white).clipShape(Capsule()).shadow(color: .black.opacity(0.15), radius: 2, y: 1)
        .frame(minHeight: 32).contentShape(Rectangle())
    }
}

private struct WalkEndPin: View {
    var body: some View {
        Image(systemName: "mappin").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
            .frame(width: 32, height: 32).background(BeaconColors.primary).clipShape(Circle())
            .overlay(Circle().stroke(.white, lineWidth: 2))
    }
}
