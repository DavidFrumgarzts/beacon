import SwiftUI

// Home is the map: it follows you while Home is open, shows a red-zone alert on top (plus a buzz)
// when you walk toward one, and has a bottom sheet with Ask Beacon, the nearest place to get help
// and Hold for SOS. This file only wires the pieces together.
struct HomeScreen: View {
    var onAsk: (String) -> Void
    var onEditContacts: () -> Void
    var onFamily: (() -> Void)? = nil
    var onOpen: (Route) -> Void = { _ in }

    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var packs: PackStore
    @EnvironmentObject private var location: LocationService
    @EnvironmentObject private var incident: IncidentEngine
    @EnvironmentObject private var city: CityService
    @State private var detector = ApproachDetector()
    @State private var sheetHeight: CGFloat = 0
    @State private var popup: String?
    @State private var checkIn: ComposeRequest?
    @State private var zoneBuzz = 0      // haptic triggers
    @State private var okTaps = 0
    @State private var looking = CityLookState.shared   // another city she asked Ask Beacon to show (CityLookMap.swift)

    var body: some View {
        let pack = packs.pack
        let here = location.lastFix?.point
        let hour = Clock.hour
        let redZone = here.flatMap { ZoneChecker.redZoneAhead($0, zones: pack.zones + city.warningZones, hour: hour) }
        let place = here.flatMap { SafePlacePicker.pick(here: $0, places: CityPlaces.helpNear(pack: pack.safePlaces, found: city.places, at: here), hour: hour) }

        // The map runs edge to edge (under the Dynamic Island and the home indicator); everything else
        // stays inside the safe area. The map is told how much of it is covered, so "you" stay in view.
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                if let look = looking.look {
                    CityLookMap(look: look, topCovered: geo.safeAreaInsets.top + 80, bottomCovered: sheetHeight + geo.safeAreaInsets.bottom).ignoresSafeArea()
                } else {
                    HomeMap(pack: pack, you: here, topCovered: geo.safeAreaInsets.top, bottomCovered: sheetHeight + geo.safeAreaInsets.bottom).ignoresSafeArea()
                }

                VStack {
                    if let redZone, let here {
                        RedZoneBanner(zone: redZone, meters: Int(ZoneChecker.distanceToZone(here, redZone))) {
                            popup = ([redZone.reasons.map { "• \($0)" }.joined(separator: "\n")] + (place.map { ["Go to: \($0.reason)"] } ?? [])).joined(separator: "\n\n")
                        }
                        .padding(16)
                    }
                    if let look = looking.look {
                        CityLookCard(look: look) { looking.look = nil }.padding(.horizontal, 16).padding(.top, redZone == nil ? 16 : 0)
                    }
                    Spacer()
                }

                HomeSheet(pack: pack, contactNames: Names.join(store.contacts.map(\.name)), place: place,
                          onAsk: onAsk,
                          onPlace: { popup = place?.reason ?? "No open place to get help is saved nearby." },
                          onImOk: imOk,
                          onPolice: { if TestMode.isOn { popup = TestMode.wouldCall(pack.police) } else { AppServices.dial(pack.police) } },
                          onSos: { incident.startSos(method: .sosButton) },
                          onEditContacts: onEditContacts, onFamily: onFamily,
                          onOpen: onOpen,
                          maxHeight: geo.size.height * 0.68, walking: city.walk != nil)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { sheetHeight = $0 })
            }
            .cityOverlay(here: here, bannerShown: redZone != nil || looking.look != nil, bottomInset: sheetHeight)
        }
        .onAppear { location.start(for: "home") }
        .onDisappear { location.stop(for: "home") }
        // Walking toward a red zone? Buzz once (ApproachDetector decides when) and the banner shows.
        .onChange(of: location.lastFix) {
            guard let fix = location.lastFix else { return }
            if detector.update(here: fix.point, zones: pack.zones + city.warningZones, hour: Clock.hour, nowMillis: Clock.nowMillis) != nil {
                zoneBuzz += 1
            }
        }
        .sensoryFeedback(.warning, trigger: zoneBuzz)
        .sensoryFeedback(.success, trigger: okTaps)
        .alert("Beacon", isPresented: .constant(popup != nil), actions: { Button("OK") { popup = nil } }, message: { Text(popup ?? "") })
        .sheet(item: $checkIn) { request in
            MessageComposer(request: request) { _ in checkIn = nil }.ignoresSafeArea()
        }
    }

    // "I'm OK": opens Messages with the calm text for every contact. In test mode, shows the text instead.
    private func imOk() {
        guard !store.contacts.isEmpty else { popup = "Add someone first (Edit)."; return }
        let request = CheckIn.request(store: store, pack: packs.pack, here: location.lastFix?.point)
        okTaps += 1
        if incident.testMode { popup = "\(TestMode.noTexts) The text would be:\n\n\(request.body)" }
        else if incident.canSendText() { checkIn = request }
        else { popup = "This device can't send texts." }
    }
}
