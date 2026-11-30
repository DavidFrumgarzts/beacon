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

// Decides what is on screen: setup on first launch, then Home (the map). The SOS screens cover
// everything whenever an SOS is active, however it was started.
struct RootView: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var incident: IncidentEngine
    @State private var path: [Route] = []

    var body: some View {
        Group {
            if store.onboardingDone { main } else { OnboardingFlow() }
        }
        .background(BeaconColors.background.ignoresSafeArea())
        // Text follows the size picked in Settings (Dynamic Type), up to the third accessibility size,
        // where the SOS screens and Home's sheet still fit on a 6.1-inch iPhone.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    private var main: some View {
        NavigationStack(path: $path) {
            HomeScreen(onAsk: { path.append(.ask($0)) }, onEditContacts: { path.append(.contacts) }, onFamily: { path.append(.family) }, onOpen: { path.append($0) })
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
        .fullScreenCover(isPresented: .constant(incident.view.phase == .sosActive || incident.view.phase == .resolved)) {
            SosFlow()
        }
    }
}
