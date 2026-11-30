import SwiftUI

// Home is the map, edge to edge, calm like a maps app (the same layout as web/live `home`): one "Ask Beacon
// anything" bar on top, one dark bar at the bottom (Help, People, SOS, Home, More). Everything else shows only
// when asked for, in a card just over the bar: Help near you, More, or what the map is showing (a walk, a city
// she looked up, a place to get help). The map follows her while Home is open, and a red-zone alert shows under
// the Ask bar (plus a buzz) when she walks toward one. This file only wires the pieces together.
struct HomeScreen: View {
    var onAsk: (String) -> Void
    var onFamily: () -> Void
    var onOpen: (Route) -> Void = { _ in }
    var visit: DeepLinkInbox.Visit? = nil   // a beacon:// link, a widget or a shortcut brought her here

    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var packs: PackStore
    @EnvironmentObject private var location: LocationService
    @EnvironmentObject private var incident: IncidentEngine
    @EnvironmentObject private var city: CityService
    @ObservedObject private var network = AppServices.shared.network
    @State private var detector = ApproachDetector()
    @State private var drawer: HomeDrawer?               // Help or More, open over the bar
    @State private var shown: SafePlacePicker.Pick?      // the place to get help she asked to see on the map
    @State private var topHeight: CGFloat = 0
    @State private var dockHeight: CGFloat = HomeBar.height + HomeBar.sosRise
    @State private var popup: String?
    @State private var zoneBuzz = 0      // haptic triggers
    @State private var okTaps = 0
    @State private var looking = CityLookState.shared   // another city she asked Ask Beacon to show (CityLookMap.swift)
    @State private var showBooking = false
    @State private var hotel = HotelCardText.now()
    @State private var pointing: DeepLink?
    @State private var pointed: UUID?

    var body: some View {
        let pack = packs.pack
        let here = location.lastFix?.point
        let help = city.help(pack, at: here).pack   // the numbers and places for where she is, not always the pack's
        let hour = Clock.hour
        let redZone = here.flatMap { ZoneChecker.redZoneAhead($0, zones: pack.zones + city.warningZones, hour: hour) }
        let place = here.flatMap { SafePlacePicker.pick(here: $0, places: help.safePlaces, hour: hour) }
        let legend = MapLegend.items(pack: pack, city: city, here: here)

        // The map runs edge to edge (under the Dynamic Island and the home indicator); everything else
        // stays inside the safe area. The map is told how much of it is covered, so "you" and a route stay in view.
        GeometryReader { geo in
            let bottomGap: CGFloat = geo.safeAreaInsets.bottom > 0 ? 6 : 16
            ZStack {
                Group {
                    if let look = looking.look {
                        CityLookMap(look: look, topCovered: geo.safeAreaInsets.top + topHeight, bottomCovered: dockHeight + geo.safeAreaInsets.bottom)
                    } else {
                        HomeMap(pack: pack, you: here, topCovered: geo.safeAreaInsets.top + topHeight, bottomCovered: dockHeight + geo.safeAreaInsets.bottom, shown: shown?.place,
                                onPlace: { name, at in walk(to: name, at: at, from: here) })
                    }
                }
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {
                        // She opened the map during an SOS: it is still on, and this brings its screen back.
                        if incident.view.phase == .sosActive {
                            Button { incident.onMap = false } label: {
                                HStack(spacing: 10) {
                                    Text("SOS on").style(.label, color: .white)
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold))
                                }
                                .foregroundStyle(.white).padding(.horizontal, 16).frame(minHeight: 48)
                                .pictureBox(BeaconRadius.card, fill: BeaconColors.red)
                            }
                            .buttonStyle(.plain).accessibilityHint("Opens your SOS")
                        }
                        HomeAskBar { onAsk("") }
                        if here == nil { HomeLocationHint(denied: location.status == .denied || location.status == .restricted) }
                        if let redZone, let here {
                            RedZoneBanner(zone: redZone, meters: Int(ZoneChecker.distanceToZone(here, redZone))) {
                                popup = ([redZone.reasons.map { "• \($0)" }.joined(separator: "\n")] + (place.map { ["Go to: \($0.reason)"] } ?? [])).joined(separator: "\n\n")
                            }
                        } else if looking.look == nil, city.walk == nil, !legend.isEmpty {
                            MapLegend(items: legend)
                        }
                    }
                    .padding(.horizontal, 16).padding(.top, 12)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { topHeight = $0 + 8 })

                    Spacer(minLength: 12)

                    VStack(spacing: HomeBar.sosRise + 8) {   // the card clears the SOS button, which stands above the bar
                        card(help: help, place: place, here: here, maxHeight: geo.size.height * 0.58)
                        HomeBar(open: drawer, pointAtSos: pointing == .sos,
                                onTab: { tab in withAnimation(.easeOut(duration: 0.15)) { drawer = HomeDrawer.afterTap(tab, open: drawer) } },
                                onPeople: onFamily,
                                goingHome: city.planning != nil,
                                onHome: { goHome(from: here) },
                                onSos: { if incident.view.phase == .sosActive { incident.onMap = false } else { incident.startSos(method: .sosButton) } })
                    }
                    .padding(.horizontal, 16).padding(.bottom, bottomGap)
                    // The map makes room for the bar and for the card about what it shows, not for Help or More:
                    // opening one of those must not move the map.
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { if drawer == nil { dockHeight = $0 + (($0 > HomeBar.height + 40) ? 0 : HomeBar.sosRise) } })
                }
            }
            .cityOverlay(here: here)
        }
        .onAppear { location.start(for: "home"); hotel = HotelCardText.now() }
        .onChange(of: city.hotel) { hotel = HotelCardText.now() }
        .onChange(of: showBooking) { hotel = HotelCardText.now() }
        .navigationDestination(isPresented: $showBooking) { StayEditor(onClose: { showBooking = false }) }
        .onDisappear { location.stop(for: "home") }
        // The city's scam list is looked up when Home shows and when the connection comes back, so it is
        // saved before she needs it offline.
        .task(id: network.isOnline) { await CityScamStore.shared.refresh(here: location.lastFix?.point, pack: packs.pack) }
        // What she just asked the map to show takes the place over the bar.
        .onChange(of: city.walk) { if city.walk != nil { drawer = nil; shown = nil } }
        .onChange(of: looking.look) { if looking.look != nil { drawer = nil; shown = nil } }
        // A link brought her here: close whatever covers Home, then ring the button it is about for a moment
        // (SOS on the bar; I'm OK in Help). It only draws; she still holds or taps the button herself.
        .onChange(of: visit, initial: true) {
            guard visit != nil else { return }
            popup = nil; showBooking = false
            city.selected = nil; city.choosingWalk = false; city.walkProblem = nil
        }
        .task(id: visit) {
            guard let visit, visit.id != pointed, visit.link == .sos || visit.link == .ok else { return }
            pointed = visit.id
            try? await Task.sleep(nanoseconds: 350_000_000) // once Home is back on screen
            withAnimation { drawer = visit.link == .ok ? .help : nil; pointing = visit.link }
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            withAnimation { pointing = nil }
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
    }

    // The one card over the bar: Help or More when she opened it; otherwise what the map is showing, if anything.
    @ViewBuilder
    private func card(help: SafetyPack, place: SafePlacePicker.Pick?, here: GeoPoint?, maxHeight: CGFloat) -> some View {
        switch drawer {
        case .help:
            HomeDrawerCard(title: "Help near you", maxHeight: maxHeight, onClose: { drawer = nil }) {
                HelpDrawer(place: place, knowsWhere: here != nil, police: help.police, pointAtOk: pointing == .ok,
                           onPlace: { looking.look = nil; drawer = nil; shown = place },
                           onImOk: imOk,
                           onPolice: { if TestMode.isOn { popup = TestMode.wouldCall(help.police) } else { AppServices.dial(help.police) } })
            }
        case .more:
            HomeDrawerCard(title: "More", maxHeight: maxHeight, onClose: { drawer = nil }) {
                MoreDrawer(items: HomeMenu.more(savedHotel: BookingStore.saved?.booking.hotel ?? city.hotel?.name, showAi: AiDebug.isOn),
                           hotelNote: BookingStore.saved == nil ? nil : hotel.detail, onPick: pick)
            }
        case nil:
            if let look = looking.look {
                CityLookCard(look: look) { looking.look = nil }
            } else if let walk = city.walk {
                FitScroll(maxHeight: maxHeight) { RouteCard(walk: walk) { city.endWalk() } }
                    .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.card, style: .continuous))
            } else if let planning = city.planning {
                PlanningCard(text: planning)
            } else if let shown {
                ShownPlaceCard(pick: shown) { self.shown = nil }
            }
        }
    }

    // She tapped a place on the map: the walk there around the areas to avoid, as when she types its name in Ask Beacon.
    private func walk(to name: String, at point: GeoPoint, from here: GeoPoint?) {
        guard city.planning == nil else { return }
        withAnimation(.easeOut(duration: 0.15)) { drawer = nil }   // so the progress card and then the route card show
        Task { await city.showWay(to: name, at: point, from: here, packZones: packs.pack.zones, online: network.isOnline) }
    }

    // One tap on the house: the safe walk back to where she's staying. No exact address saved yet: ask for it.
    private func goHome(from here: GeoPoint?) {
        guard city.planning == nil else { return }
        guard let home = city.hotel ?? BookingStore.saved.flatMap({ BookingStore.hotel(for: $0) }) else { drawer = nil; showBooking = true; return }
        guard let here else { popup = "Beacon doesn't know where you are yet. Allow location and try again."; return }
        if here.meters(to: home.point) < 60 { popup = "You're already there."; return }
        looking.look = nil
        withAnimation(.easeOut(duration: 0.15)) { drawer = nil }
        // Not planWalk: this card says so when the only way goes through an area to avoid.
        Task { await city.showWay(to: home.name, at: home.point, from: here, packZones: packs.pack.zones, online: network.isOnline) }
    }

    private func pick(_ row: HomeMenu.Row) {
        switch row {
        case .scan: onOpen(.scan)
        case .hotel: showBooking = true
        case .scams: onOpen(.cityScams)
        case .ai: onOpen(.aiInBeacon)
        }
    }

    // "I'm OK": a push alert to her people. It says whether it was really sent.
    private func imOk() {
        guard !store.contacts.isEmpty else { popup = "Add someone first, in People."; return }
        let alerts = AppServices.shared.family.alerts
        let fields = CheckIn.fields(store: store, here: location.lastFix?.point, paused: AppServices.shared.family.answering.paused)
        Task {
            let outcome = await alerts.alert(.ok, fields)
            if case .sent(let count) = outcome, count > 0 { okTaps += 1 }
            popup = CheckIn.result(outcome, testMode: alerts.testMode)
        }
    }
}
