import SwiftUI

// Setup's trip step. It opens on "Where are you staying?" (Figma "Beacon onboarding (new look)", screen 05; the
// website's `stay()` in web/live/js/onboard.js): one picture screen in the intro's look, with its choices
// stacked under the words and Skip at the bottom left.
// - "Paste my hotel booking" opens the booking check (Features/Booking), where she pastes the confirmation.
// - "Type my address" shows a field; "Save this address" runs the same check on it (BookingFlow.checkAddress:
//   the map, hospitals around it, the drive to the nearest one) and saves it as the one saved place, then the
//   booking check's result screen shows what was found, with Next.
// The iPhone app cannot read mail, so there is no "find it in my email" here. Words and choices: Logic/StayPage.swift.
struct StayStep: View {
    var onNext: () -> Void      // Skip, or Next after a check

    @State private var pasting = false
    @State private var checked: BookingCheck?   // the address she just saved

    var body: some View {
        if let checked {
            BookingScreen(mode: .onboarding, onBack: { self.checked = nil }, onNext: onNext, first: checked)
        } else if pasting {
            BookingScreen(mode: .onboarding, onBack: { pasting = false }, onNext: onNext)
        } else {
            StayScreen(onPaste: { pasting = true }, onSaved: { checked = $0 }, onSkip: onNext)
        }
    }
}

// The picture screen itself.
private struct StayScreen: View {
    var onPaste: () -> Void
    var onSaved: (BookingCheck) -> Void
    var onSkip: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var typing = false       // the address field is showing in place of the two choices
    @State private var address = ""
    @State private var busy = false
    @State private var stage = 1
    @State private var note = ""            // why the address wasn't saved
    @State private var shown = false        // the picture has faded in
    @State private var saved = 0            // haptic trigger
    @FocusState private var focused: Bool

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    art
                        .frame(minHeight: focused ? 90 : 170, maxHeight: 360)   // the website's sizes; smaller while the keyboard is up
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.horizontal, IntroLayout.artSide).padding(.top, IntroLayout.artTop)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(StayPage.title).style(IntroLook.headline).fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text(StayPage.text).style(IntroLook.line).fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 320, alignment: .topLeading).padding(.top, 14)
                        VStack(alignment: .leading, spacing: 10) {
                            if typing { form } else { choices }
                            link(StayPage.skip, action: onSkip)
                        }
                        .padding(.top, 20)
                    }
                    .padding(.horizontal, IntroLayout.side)
                }
                .padding(.bottom, 12)
                .frame(minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(StayPage.tint.color.ignoresSafeArea())
        .sensoryFeedback(.success, trigger: saved)
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(.easeOut(duration: 0.45)) { shown = true } }
        }
    }

    // The intro's flat shapes with the one picture on top. VoiceOver reads it as one image.
    private var art: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                IntroShapes(color: StayPage.tint.shapeColor, mirrored: false, size: geo.size)
                Image(decorative: StayPage.imageName).resizable().aspectRatio(contentMode: .fit)
                    .frame(maxWidth: geo.size.width, maxHeight: geo.size.height * 0.92)
                    .padding(.bottom, geo.size.height * 0.08)
                    .opacity(shown ? 1 : 0)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StayPage.description)
        .accessibilityAddTraits(.isImage)
    }

    // The two choices, as StayPage lists them.
    @ViewBuilder private var choices: some View {
        ForEach(StayPage.choices, id: \.self) { choice in
            switch choice {
            case .pasteBooking:
                PrimaryButton(label: choice.label, action: onPaste)
                Text(StayPage.pasteNote).style(.small).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 2).padding(.bottom, 4)
            case .typeAddress:
                SecondaryButton(label: choice.label) { typing = true; focused = true }
            }
        }
    }

    @ViewBuilder private var form: some View {
        TextField(StayPage.placeholder, text: $address)
            .beaconFont(.body).foregroundStyle(BeaconColors.text)
            .textContentType(.fullStreetAddress).autocorrectionDisabled().submitLabel(.done)
            .focused($focused).onSubmit(save).disabled(busy)
            .padding(.horizontal, 16).frame(minHeight: 52)
            .background(BeaconColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.field, style: .continuous))
            .accessibilityLabel(StayPage.fieldLabel)
        PrimaryButton(label: StayPage.save, enabled: StayPage.canSave(address) && !busy, action: save)
        if busy {
            Text(StayPage.checking(stage: stage)).style(IntroLook.note).fixedSize(horizontal: false, vertical: true)
        } else if !note.isEmpty {
            Text(note).style(IntroLook.note).fixedSize(horizontal: false, vertical: true)
        }
        if !busy { link(StayPage.pasteInstead, action: onPaste) }
    }

    // A plain text button at the left, as on the intro.
    private func link(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).beaconFont(.label).foregroundStyle(BeaconColors.text)
                .frame(minWidth: BeaconSize.minTap, minHeight: BeaconSize.minTap, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // Finds the address on the map, checks the hospitals and the drive, and saves it (BookingFlow.checkAddress).
    private func save() {
        guard StayPage.canSave(address), !busy else { return }
        guard AppServices.shared.network.isOnline else { return say(StayPage.needsConnection) }
        focused = false
        busy = true; stage = 1; note = ""
        Task {
            let outcome = await BookingFlow.checkAddress(address) { s, _ in stage = s }
            busy = false
            switch outcome {
            case .success(let check): saved += 1; onSaved(check)
            case .failure: say(StayPage.failure(online: AppServices.shared.network.isOnline))
            }
        }
    }

    private func say(_ words: String) {
        note = words
        AccessibilityNotification.Announcement(words).post()
    }
}
