import SwiftUI

// Home is the map: it follows you while Home is open, shows a red-zone alert on top (plus a buzz)
// when you walk toward one, and has a bottom sheet with Ask Beacon, the nearest place to get help
// and Hold for SOS. This file only wires the pieces together.
struct HomeScreen: View {
    var onAsk: (String) -> Void
    var onEditContacts: () -> Void
    var onFamily: (() -> Void)? = nil
    var onOpen: (Route) -> Void = { _ in }
    var visit: DeepLinkInbox.Visit? = nil   // a beacon:// link, a widget or a shortcut brought her here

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
    @State private var showBooking = false
    @State private var hotel = HotelCardText.now()

    var body: some View {
        let pack = packs.pack
        let here = location.lastFix?.point
        let help = city.help(pack, at: here).pack   // the numbers and places for where she is, not always the pack's
        let hour = Clock.hour
        let redZone = here.flatMap { ZoneChecker.redZoneAhead($0, zones: pack.zones + city.warningZones, hour: hour) }
        let place = here.flatMap { SafePlacePicker.pick(here: $0, places: help.safePlaces, hour: hour) }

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

                HomeSheet(pack: help, contactNames: Names.join(store.contacts.map(\.name)), place: place,
                          onAsk: onAsk,
                          onPlace: { popup = place?.reason ?? "No open place to get help is saved nearby." },
                          onImOk: imOk,
                          onPolice: { if TestMode.isOn { popup = TestMode.wouldCall(help.police) } else { AppServices.dial(help.police) } },
                          onSos: { incident.startSos(method: .sosButton) },
                          onEditContacts: onEditContacts, onFamily: onFamily,
                          onOpen: onOpen,
                          hotel: hotel, onHotel: { showBooking = true },
                          maxHeight: geo.size.height * 0.68, walking: city.walk != nil, visit: visit)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { sheetHeight = $0 })
            }
            .cityOverlay(here: here, bannerShown: redZone != nil || looking.look != nil, bottomInset: sheetHeight)
        }
        .onAppear { location.start(for: "home"); hotel = HotelCardText.now() }
        .onChange(of: city.hotel) { hotel = HotelCardText.now() }
        .onChange(of: showBooking) { hotel = HotelCardText.now() }
        .navigationDestination(isPresented: $showBooking) { BookingScreen(onBack: { showBooking = false }) }
        .onDisappear { location.stop(for: "home") }
        // Close whatever covers Home, so "Hold for SOS" is in view.
        .onChange(of: visit, initial: true) {
            guard visit != nil else { return }
            popup = nil; checkIn = nil; showBooking = false
            city.selected = nil; city.choosingWalk = false; city.walkProblem = nil
        }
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
        let request = CheckIn.request(store: store, pack: city.help(packs.pack, at: location.lastFix?.point).pack, here: location.lastFix?.point)
        okTaps += 1
        if incident.testMode { popup = "\(TestMode.noTexts) The text would be:\n\n\(request.body)" }
        else if incident.canSendText() { checkIn = request }
        else { popup = "This device can't send texts." }
    }
}
