import SwiftUI

// One line of the chat. `fromYou` = the traveler's question; otherwise Beacon's answer, with where it was written.
private struct ChatLine: Identifiable, Equatable {
    let id = UUID()
    var fromYou: Bool
    var text: String
    var look: CityLook? = nil     // another city's areas to avoid, looked up (not an AI answer): offers its map
    var plain = false             // about a route to a place she typed: not an AI answer and not from the pack
}

// Chat with Beacon (web/live `ask`): Beacon's lighthouse at the top, your question in a blue bubble,
// Beacon's answer on a full-width white card (numbered steps when it gives steps) with an
// "On device" / "Cloud" badge, and a box at the bottom to type the next one. It keeps the last answers in mind for follow-ups.
// `firstQuestion` is what was tapped on Home ("" opens an empty chat).
struct AskBeaconScreen: View {
    var firstQuestion: String

    @EnvironmentObject private var packs: PackStore
    @EnvironmentObject private var location: LocationService
    @EnvironmentObject private var city: CityService
    @EnvironmentObject private var incident: IncidentEngine
    @Environment(\.dismiss) private var dismiss
    @State private var lines: [ChatLine] = []
    @State private var typed = ""
    @State private var thinking = false
    @State private var lookingUp: String?  // "Looking up areas to avoid in Lisbon…", while that runs
    @State private var gettingHelp = false // she is being followed: the way to the police is being worked out
    @State private var asked = 0          // haptic trigger: a question was sent
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                HStack { BackButton { dismiss() }; Spacer() }
                BeaconMark(thinking: thinking)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(lines) { line in
                            Group {
                                if line.fromYou { QuestionBubble(text: line.text) }
                                else if let look = line.look { CityLookAnswer(text: line.text, look: look) { CityLookState.shared.look = look; dismiss() } }
                                else if line.plain { WhiteCard(padding: 16) { Text(line.text).style(.body).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) } }
                                else { AnswerCard(text: line.text) }
                            }
                            .id(line.id)
                        }
                        if let lookingUp { CityLookWaiting(text: lookingUp).id("thinking") }
                        else if thinking { ThinkingCard().id("thinking") }
                        if lines.isEmpty && !thinking {
                            QuickPickChips(options: ["Is this area OK now?", "Where can I get help?", "I think I'm being followed"]) { ask($0) }.padding(.top, 8)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 16)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: lines) { withAnimation { proxy.scrollTo(lines.last?.id, anchor: .bottom) } }
                .onChange(of: lookingUp) { if lookingUp != nil { withAnimation { proxy.scrollTo("thinking", anchor: .bottom) } } }
                // The keyboard pushes the box up (the screen keeps out of its way); keep the newest answer in sight.
                .onChange(of: typing) { if typing, let last = lines.last?.id { withAnimation { proxy.scrollTo(last, anchor: .bottom) } } }
            }
            AskBox(icon: "arrow.up", iconLabel: "Send", action: { ask(typed) }) {
                TextField(lines.isEmpty ? "Ask Beacon anything" : "Ask a follow-up", text: $typed).beaconFont(.body).foregroundStyle(BeaconColors.text)
                    .submitLabel(.send).onSubmit { ask(typed) }.focused($typing)
            }
        }
        .padding(.horizontal, BeaconSpacing.sheet).padding(.vertical, 12)
        .background(BeaconColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.impact(weight: .light), trigger: asked)
        // She went back: a route still being worked out must not take the place of her walk later, with no tap from her.
        // Not when an SOS only covers this screen, and not the way to the police: that one only gives way to Navigate.
        .onDisappear { if !incident.onScreen, !gettingHelp { city.dropAskRoutes() } }
        .task {
            #if DEBUG
            // Debug builds: `-askSample YES` shows one question with the saved rules' answer (no AI), for screenshots.
            if UserDefaults.standard.bool(forKey: "askSample") && lines.isEmpty {
                let question = "Where can I get help?", here = location.lastFix?.point
                lines = [ChatLine(fromYou: true, text: question),
                         ChatLine(fromYou: false, text: AskBeaconRules.answer(question: question, pack: city.help(packs.pack, at: here).pack, here: here, hour: Clock.hour))]
                return
            }
            #endif
            if !firstQuestion.isBlank && lines.isEmpty { ask(firstQuestion) }
        }
    }

    private func ask(_ question: String) {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !thinking else { return }
        // The earlier question/answer pairs, so follow-ups make sense.
        var earlier: [(q: String, a: String)] = []
        var i = 0
        while i + 1 < lines.count { earlier.append((lines[i].text, lines[i + 1].text)); i += 2 }
        lines.append(ChatLine(fromYou: true, text: q))
        asked += 1
        typed = ""
        thinking = true
        let here = location.lastFix?.point
        let help = city.help(packs.pack, at: here)   // numbers, embassy, places and areas for where she is
        let areas = AvoidArea.lines(city.researched, at: here)   // researched for the city she is in (web: areaLines)
        let cityNow = city.city.name.isEmpty ? packs.pack.city : city.city.name   // the city she is in is answered as usual
        let routes = city.askRoutes   // from now, so it also counts while the place's name is looked up
        Task {
            // She is being followed now: no chat answer to read, straight to the map with the way to a police station.
            if FollowedHelp.isFollowed(q), let here, let pick = FollowedHelp.pick(here: here, places: help.pack.safePlaces, hour: Clock.hour) {
                await goToHelp(pick, police: help.numbers.police, from: here, asked: routes)
                return
            }
            // An address or "directions to X", as in a maps app: the walking route from here, around the areas to avoid, on the map.
            if let dest = Destination.from(q) { _ = await goTo(dest, quiet: false, from: here, asked: routes); return }
            // A few words that aren't a question about safety ("Navy Pier"): try them as a place nearby first.
            let bare = Destination.bare(q), might = Destination.mightBePlace(q)
            if might, await goTo(bare, quiet: true, from: here, asked: routes) { return }
            // "Show me the dangerous areas in Lisbon" (before booking a hotel there): look that city up and offer its map.
            // nil when it isn't that kind of question or the lookup can't run; then Beacon answers as usual.
            let look = await CityLookup.look(question: q, currentCity: cityNow) { lookingUp = AreaLookup.waiting($0) }
            lookingUp = nil
            if let look {
                thinking = false
                lines.append(ChatLine(fromYou: false, text: AreaLookup.answer(look), look: look))
                return
            }
            let answer = await AskBeacon.answer(question: q, earlier: earlier, pack: help.pack, here: here, areas: areas, numbersKnown: help.numbers.known)
            // Nothing to say about it: before giving up, see if it is a place she wants to walk to.
            if !might, Destination.gaveUp(answer.text), await goTo(bare, quiet: true, from: here, asked: routes) { return }
            thinking = false
            lines.append(ChatLine(fromYou: false, text: answer.text))
        }
    }
}

extension AskBeaconScreen {
    // Where to go and the police number show at once, and stay if there's no signal or no route. When the walk
    // around the areas to avoid is ready, the map opens on it.
    fileprivate func goToHelp(_ pick: SafePlacePicker.Pick, police: String, from here: GeoPoint, asked: Int) async {
        lines.append(ChatLine(fromYou: false, text: FollowedHelp.text(pick, police: police), plain: true))
        gettingHelp = true
        defer { lookingUp = nil; thinking = false; gettingHelp = false }
        lookingUp = Destination.working(pick.place.name)
        let place = CityService.Place(name: pick.place.name, lat: pick.place.lat, lng: pick.place.lng)
        guard case .shown = await city.showWay(from: here, to: place, packZones: packs.pack.zones, asked: asked) else { return }
        CityLookState.shared.look = nil
        dismiss()
    }

    // Finds the place near her, works out the walk around the areas to avoid, and opens the map on it.
    // quiet: the text only might be a place; if it isn't one nearby, say nothing (false) and let Beacon answer.
    fileprivate func goTo(_ dest: String, quiet: Bool, from here: GeoPoint?, asked: Int) async -> Bool {
        func say(_ reply: String) { lookingUp = nil; thinking = false; lines.append(ChatLine(fromYou: false, text: reply, plain: true)) }
        func sayNo(_ reply: String) -> Bool { if !quiet { say(reply) }; return !quiet }
        guard let here else { return sayNo(Destination.noLocation) }
        // Offline, only the saved places have names. That's a hint, so a name that isn't saved is still looked up.
        let online = AppServices.shared.network.isOnline
        if !quiet { lookingUp = Destination.finding(dest) }
        func saved() -> CityService.Place? { city.savedPlace(named: dest, also: city.help(packs.pack, at: here).pack.safePlaces) }
        var place = online ? nil : saved()
        if place == nil && (online || !quiet) { place = await city.findPlace(dest, near: here, nearOnly: true) }
        if place == nil && !quiet { place = await city.findPlace(dest, near: here, nearOnly: false) }
        if place == nil && online && !quiet { place = saved() }   // connected, but the lookup didn't answer
        lookingUp = nil
        guard let place else { return sayNo(online ? Destination.notFound(dest) : Destination.offline) }
        let far = Int(here.meters(to: place.point))
        if far > Destination.maxWalkMetres { return sayNo(Destination.tooFar(place.name, metres: far)) }
        lookingUp = Destination.working(place.name)
        switch await city.showWay(from: here, to: place, packZones: packs.pack.zones, asked: asked) {
        case .busy: say(Destination.noStreets(online: online))
        case .noRoute: say(Destination.noRoute(place.name))
        case .dropped: lookingUp = nil; thinking = false   // she left, or is navigating another walk
        case .shown:   // straight to the map, as a maps app does
            lookingUp = nil; thinking = false
            CityLookState.shared.look = nil
            dismiss()
        }
        return true
    }
}

// Your question (Figma "08"): a blue bubble on the left, in quotes like the design.
private struct QuestionBubble: View {
    var text: String

    var body: some View {
        Text("\u{201C}\(text)\u{201D}").style(.label, color: .white)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .pictureBox(BeaconRadius.bubble, fill: BeaconColors.primary)
            .frame(maxWidth: 320, alignment: .leading)
            .accessibilityLabel("You asked: \(text)")
    }
}

// Beacon's answer (Figma "08"): a full-width white card. When the answer is a list of numbered steps,
// the line before them is the heading and each step gets a number on a light blue circle.
private struct AnswerCard: View {
    var text: String

    var body: some View {
        let parts = AnswerParts(text)
        WhiteCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                if let heading = parts.heading {
                    Text(heading).style(parts.steps.isEmpty ? .body : .heading).fixedSize(horizontal: false, vertical: true)
                }
                ForEach(Array(parts.steps.enumerated()), id: \.offset) { index, step in
                    NumberedStep(number: index + 1, text: step)
                }
                if let after = parts.after {
                    Text(after).style(.body).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .textSelection(.enabled)
    }
}

// Splits an answer into the line before the steps, the numbered steps ("1. …" or "1) …"), and anything after.
// Only for display: the answer text itself is unchanged. With no numbered lines, it is all `heading`.
private struct AnswerParts {
    var heading: String?
    var steps: [String] = []
    var after: String?

    init(_ text: String) {
        var before: [String] = [], after: [String] = []
        for raw in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if let step = Self.step(line), after.isEmpty { steps.append(step) }
            else if steps.isEmpty { before.append(line) }
            else { after.append(line) }
        }
        heading = before.isEmpty ? nil : before.joined(separator: "\n")
        self.after = after.isEmpty ? nil : after.joined(separator: "\n")
    }

    // "2. Pass the police station" -> "Pass the police station"; nil when the line is not a numbered step.
    private static func step(_ line: String) -> String? {
        let digits = line.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 2 else { return nil }
        let rest = line.dropFirst(digits.count)
        guard let mark = rest.first, mark == "." || mark == ")" else { return nil }
        let body = rest.dropFirst().trimmingCharacters(in: .whitespaces)
        return body.isEmpty ? nil : body
    }
}

// While Beacon is working on an answer: a small outlined bubble with three dots (the lighthouse at the top pulses too).
private struct ThinkingCard: View {
    var body: some View {
        Text("…").style(.heading, color: BeaconColors.textMuted)
            .padding(.horizontal, 18).padding(.vertical, 10)
            .pictureBox(BeaconRadius.bubble)
            .accessibilityLabel("Beacon is answering")
    }
}
