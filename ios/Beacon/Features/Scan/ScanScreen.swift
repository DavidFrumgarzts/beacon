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
                ScreenHeader(title: "Is this legit?") { dismiss() }
                if let photo, step != .start {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(maxWidth: .infinity).frame(height: step == .checking ? 300 : 170)
                        .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.card, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: BeaconRadius.card, style: .continuous).strokeBorder(BeaconColors.text, lineWidth: PictureLook.outline))
                        .accessibilityLabel("Your photo")
                }
                switch step {
                case .start: startCard
                case .checking: checkingCard
                case .describe(let note): describeCard(note: note)
                case .verdict(let verdict, _): VerdictCard(verdict: verdict, city: city)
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

    // That the photo goes online, and an empty list, are always in view. What to photograph and what it is checked
    // against open when she taps the line.
    private var startCard: some View {
        WhiteCard(padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                WithDetails(about: "the photo", tapRow: true) {
                    HStack(spacing: 12) {
                        IconTile(systemName: "camera")
                        Text("Take a photo of what's in front of you").style(.label).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                } details: {
                    VStack(alignment: .leading, spacing: 4) {
                        DetailsText(text: "An ATM, a taxi offer, a ticket seller, a menu or a sign.")
                        if !scams.isEmpty { DetailsText(text: "Beacon checks it against \(scams.count) scams reported in \(city).") }
                    }
                }
                Text("Beacon sends the photo online to check it.").style(.body).fixedSize(horizontal: false, vertical: true)
                if scams.isEmpty {
                    Text("Beacon has no scams saved for \(city) yet.").style(.small).fixedSize(horizontal: false, vertical: true)
                }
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
                    .pictureBox(BeaconRadius.field, fill: BeaconColors.background)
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
                SecondaryButton(label: "Choose a photo") { showLibrary = true }
                LinkButton(label: "Describe it instead", color: BeaconColors.primary) { step = .describe(note: ""); typing = true }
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

// The answer (Figma "Scan 03 / 04"): a colored dot and the verdict, the scam it looks like,
// what happens, what to do, a better option, and where the warning comes from.
private struct VerdictCard: View {
    var verdict: ScamVerdict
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
