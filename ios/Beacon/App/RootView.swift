import SwiftUI

// Every screen in the app that Home can open, and how to get there.
enum Route: Hashable {
    case ask(String)   // Ask Beacon; the string is a question to ask straight away ("" = empty chat)
    case contacts
    case family        // family link, answers and alerts (Features/Family)
    case aiInBeacon    // "AI in Beacon": where the AI runs and its last answers
    case cityScams     // scams reported in the city you're in
    case scam(Scam)    // one of them
    case scan          // "Is this legit?": the scam photo check
}

// The screens a beacon:// link opens on top of Home. A link gets a screen and nothing else: there is no way
// from here to the incident, so beacon://sos can't start an SOS.
extension DeepLink {
    var screens: [Route] { self == .ask ? [.ask("")] : [] }
}

// Decides what is on screen: setup on first launch, then Home (the map). The SOS screens cover
// everything when an SOS starts, however it was started. From the SOS screen she can open the map (and the walk
// to a place to get help); the SOS stays on, and Home's red "SOS on" bar brings the screen back.
struct RootView: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var incident: IncidentEngine
    @ObservedObject private var inbox = DeepLinkInbox.shared
    @State private var path: [Route] = []
    @State private var showSos = false   // the SOS screens are up (follows sosOnScreen)
    @State private var pointAt: DeepLinkInbox.Visit?   // Home closes its sheets and points at the button the link is about

    var body: some View {
        Group {
            if store.onboardingDone { main } else { OnboardingFlow() }
        }
        .background(BeaconColors.background.ignoresSafeArea())
        // Text follows the size picked in Settings (Dynamic Type), up to the third accessibility size,
        // where the SOS screens and Home's sheet still fit on a 6.1-inch iPhone.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .onOpenURL { url in if let link = DeepLink(url) { inbox.open(link) } }
        .onChange(of: inbox.visit, initial: true) { show(inbox.visit) }
    }

    // During setup or an SOS a link changes nothing: those screens stay.
    private func show(_ visit: DeepLinkInbox.Visit?) {
        guard let visit else { return }
        inbox.done()
        guard store.onboardingDone, incident.view.phase == .inactive else { return }
        path = visit.link.screens
        pointAt = visit
    }

    // Up while an SOS is on or has just ended, unless she opened the map from it.
    private var sosOnScreen: Bool {
        incident.view.phase == .resolved || (incident.view.phase == .sosActive && !incident.onMap)
    }

    private var main: some View {
        NavigationStack(path: $path) {
            HomeScreen(onAsk: { path.append(.ask($0)) }, onEditContacts: { path.append(.contacts) }, onFamily: { path.append(.family) }, onOpen: { path.append($0) }, visit: pointAt)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .ask(let question): AskBeaconScreen(firstQuestion: question)
                    case .contacts: ContactsScreen()
                    case .family: FamilyScreen()
                    case .aiInBeacon: AiInBeaconScreen()
                    case .cityScams: CityScamsScreen()
                    case .scam(let scam): ScamDetailScreen(scam: scam)
                    case .scan: ScanScreen()
                    }
                }
        }
        #if DEBUG
        // Debug builds: `-openScan YES` opens the scam check straight away (screenshots, demos).
        .task { if UserDefaults.standard.bool(forKey: "openScan") && path.isEmpty { path = [.scan] } }
        #endif
        .fullScreenCover(isPresented: $showSos) {
            SosFlow()
        }
        .onChange(of: sosOnScreen, initial: true) { showSos = sosOnScreen }
        .onChange(of: incident.view.phase) { if incident.view.phase != .sosActive { incident.onMap = false } }
    }
}
