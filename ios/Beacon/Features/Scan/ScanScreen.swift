import PhotosUI
import SwiftUI

// "Is this legit?" (Figma "Scan 01–04"): she photographs what's in front of her (an ATM, a taxi offer, a
// ticket seller, a menu, a sign). The AI picks which scam saved for this city the photo shows, or none, and the
// verdict card says Walk away / Be careful / Nothing saved about this, with what to do. With no AI (or a photo it can't
// read) she says what she sees and plain rules match her words against the same list.
struct ScanScreen: View {
    @EnvironmentObject private var packs: PackStore
    @EnvironmentObject private var location: LocationService
    @ObservedObject private var store = CityScamStore.shared   // the same city and list as "Scams here"
    @Environment(\.dismiss) private var dismiss

    private enum Step: Equatable { case start, checking, describe(note: String), verdict(ScamVerdict, ranOnDevice: Bool?) }

    @State private var step: Step = .start
    @State private var photo: UIImage?
    @State private var pickedItem: PhotosPickerItem?
    @State private var showLibrary = false
    @State private var showCamera = false
    @State private var typed = ""
    @State private var shownAt = Date.distantPast   // when the verdict arrived
    @State private var done = 0   // haptic trigger: a verdict arrived
    @FocusState private var typing: Bool

    private var city: String { store.city.isEmpty ? "this city" : store.city }
    private var scams: [Scam] { store.scams }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 0) {
                    BackButton { dismiss() }
                    Text("Is this legit?").style(.title).accessibilityAddTraits(.isHeader)
                        .padding(.leading, -8)   // the back button's tap area is wider than its arrow (Figma: 12 pt gap)
                }
                if let photo, step != .start {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(maxWidth: .infinity).frame(height: step == .checking ? 300 : 170)
                        .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.card, style: .continuous))
                        .accessibilityLabel("Your photo")
                }
                switch step {
                case .start: startCard
                case .checking: checkingCard
                case .describe(let note): describeCard(note: note)
                case .verdict(let verdict, let ranOnDevice): VerdictCard(verdict: verdict, ranOnDevice: ranOnDevice, city: city)
                }
            }
            .padding(.horizontal, BeaconSpacing.screen).padding(.top, 4).padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { actions }
        .background(BeaconColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .photosPicker(isPresented: $showLibrary, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { Task { await loadPicked() } }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                showCamera = false
                if let image { check(image) }
            }
            .ignoresSafeArea()
        }
        .sensoryFeedback(.success, trigger: done)
        .task {
            await store.refresh(here: location.lastFix?.point, pack: packs.pack)
            #if DEBUG
            // Debug builds: `-scanSays "…"` checks those words straight away (screenshots of the verdict card).
            if let words = UserDefaults.standard.string(forKey: "scanSays"), step == .start { typed = words; checkWords() }
            #endif
        }
    }

    // MARK: Cards

    private var startCard: some View {
        WhiteCard(padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                IconTile(systemName: "camera")
                Text("Take a photo of what's in front of you: an ATM, a taxi offer, a ticket seller, a menu or a sign. Cloud AI checks the photo.")
                    .style(.body).fixedSize(horizontal: false, vertical: true)
                Text(scams.isEmpty ? "Beacon has no scams saved for \(city) yet." : "Beacon checks it against \(scams.count) scams reported in \(city).")
                    .style(.small).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var checkingCard: some View {
        WhiteCard(padding: 18) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    ProgressView().tint(BeaconColors.primary)
                    Text("Looking at your photo…").style(.label)
                }
                Text("Checking it against \(scams.count) scams reported in \(city).").style(.small).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func describeCard(note: String) -> some View {
        WhiteCard(padding: 20) {
            VStack(alignment: .leading, spacing: 12) {
                if !note.isEmpty { Text(note).style(.small).fixedSize(horizontal: false, vertical: true) }
                Text("What do you see?").style(.heading)
                TextField("A man offering to change money", text: $typed, axis: .vertical)
                    .beaconFont(.body).foregroundStyle(BeaconColors.text)
                    .lineLimit(1...4)
                    .padding(.horizontal, 16).padding(.vertical, 14)
                    .background(BeaconColors.surfaceAlt)
                    .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.field, style: .continuous))
                    .focused($typing)
                    .submitLabel(.done)
                    .onSubmit(checkWords)
                    // A field that grows adds a new line on Done instead of submitting: take it as Done.
                    .onChange(of: typed) { if typed.hasSuffix("\n") { typed = typed.trimmingCharacters(in: .newlines); checkWords() } }
            }
        }
    }

    // MARK: Bottom buttons

    @ViewBuilder private var actions: some View {
        VStack(spacing: 10) {
            switch step {
            case .start:
                PrimaryButton(label: "Take a photo") { if CameraPicker.isAvailable { showCamera = true } else { showLibrary = true } }
                QuietButton(label: "Choose a photo") { showLibrary = true }
                linkButton("Describe it instead") { step = .describe(note: ""); typing = true }
            case .checking:
                EmptyView()
            case .describe:
                PrimaryButton(label: "Check it", enabled: !typed.isBlank, action: checkWords)
            case .verdict:
                PrimaryButton(label: "Scan something else", action: reset)
            }
        }
        .padding(.horizontal, BeaconSpacing.screen).padding(.top, 8).padding(.bottom, 8)
        .background(BeaconColors.background)
    }

    private func linkButton(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).style(.label, color: BeaconColors.primary).frame(maxWidth: .infinity, minHeight: BeaconSize.minTap).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func loadPicked() async {
        guard let item = pickedItem else { return }
        pickedItem = nil
        if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { check(image) }
    }

    private func check(_ image: UIImage) {
        photo = image
        typed = ""
        guard !scams.isEmpty else { step = .describe(note: "Nothing saved for \(city) yet, so say what you see."); return }
        guard let jpeg = SmallJpeg.make(image) else { step = .describe(note: "Couldn't open the photo. Say what you see."); return }
        step = .checking
        let city = city, scams = scams
        Task {
            if let result = await ScanPhoto.check(jpeg: jpeg, city: city, scams: scams) {
                step = .verdict(result.verdict, ranOnDevice: result.ranOnDevice)
                done += 1
            } else {
                step = .describe(note: "Couldn't check the photo here. Say what you see.")
            }
        }
    }

    private func checkWords() {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        typing = false
        shownAt = Date()
        step = .verdict(ScamCheck.judge(text: text, scams: scams), ranOnDevice: nil)
        done += 1
    }

    private func reset() {
        guard Date().timeIntervalSince(shownAt) > 1 else { return }   // a double tap on "Check it" must not throw the answer away
        step = .start
        photo = nil
        typed = ""
    }
}

// The answer (Figma "Scan 03 / 04"): a colored dot and the verdict, where it was written, the scam it looks
// like, what happens, what to do, a better option, and where the warning comes from.
private struct VerdictCard: View {
    var verdict: ScamVerdict
    var ranOnDevice: Bool?
    var city: String

    var body: some View {
        let (title, dot): (String, Color) = switch verdict.level {
        case .walk: ("Walk away", BeaconColors.amber)
        case .careful: ("Be careful", BeaconColors.yellow)
        case .unknown: ("Nothing saved about this", BeaconColors.textMuted)   // never green: no match doesn't mean safe
        }
        WhiteCard(padding: 20) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Circle().fill(dot).frame(width: 12, height: 12).accessibilityHidden(true)
                    Text(title).style(.title).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    InferenceBadge(ranOnDevice: ranOnDevice, noAiLabel: "Saved rules")
                        .fixedSize()
                }
                if let w = verdict.warning {
                    Text("Looks like: \(w.title)").style(.heading).fixedSize(horizontal: false, vertical: true)
                }
                Text(verdict.warning == nil ? "This doesn't match any scam saved for \(city). That doesn't mean it's safe." : verdict.why)
                    .style(.body).fixedSize(horizontal: false, vertical: true)
                if let travelersSay = verdict.warning?.travelersSay, !travelersSay.isEmpty {
                    labeled("Reports say:", travelersSay)
                }
                labeled("What to do:", verdict.whatToDo)
                if !verdict.saferOption.isEmpty { labeled("Better:", verdict.saferOption) }
                let foot = [verdict.seen.isEmpty ? nil : "Seen: \(verdict.seen)", verdict.warning.map { CityScams.origin($0, city: city) }].compactMap { $0 }
                if !foot.isEmpty { Text(foot.joined(separator: "\n")).style(.small).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .textSelection(.enabled)
    }

    private func labeled(_ label: String, _ text: String) -> some View {
        (Text(label + " ").font(TextLook.label.font) + Text(text)).style(.body).fixedSize(horizontal: false, vertical: true)
    }
}

// The white second button (Figma "Button/Quiet"): same size as PrimaryButton, ink label.
private struct QuietButton: View {
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label).style(.label)
                .frame(maxWidth: .infinity).frame(minHeight: BeaconSize.button)
                .background(BeaconColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.button, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: BeaconRadius.button, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
