import SwiftUI

// Setup's trip step. It opens on "Where are you staying?" (Figma "Beacon onboarding (new look)", screen 05; the
// website's `stay()` in web/live/js/onboard.js): one picture screen in the intro's look (PicturePage.swift), with
// its choices stacked under the headline and Skip at the bottom left.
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

    @State private var typing = false       // the address field is showing in place of the two choices
    @State private var address = ""
    @State private var busy = false
    @State private var stage = 1
    @State private var note = ""            // why the address wasn't saved
    @State private var saved = 0            // haptic trigger
    @FocusState private var focused: Bool

    var body: some View {
        PicturePage(tint: StayPage.tint, imageName: StayPage.imageName, description: StayPage.description, compact: focused, artMax: 360) {
            PictureHeadline(text: StayPage.title)
            VStack(alignment: .leading, spacing: 10) {
                if typing { form } else { choices }
                LinkButton(label: StayPage.skip, action: onSkip)
            }
            .padding(.top, 20)
        }
        .sensoryFeedback(.success, trigger: saved)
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
            .fieldBox()
            .accessibilityLabel(StayPage.fieldLabel)
        PrimaryButton(label: StayPage.save, enabled: StayPage.canSave(address) && !busy, action: save)
        if busy {
            Text(StayPage.checking(stage: stage)).style(IntroLook.note).fixedSize(horizontal: false, vertical: true)
        } else if !note.isEmpty {
            Text(note).style(IntroLook.note).fixedSize(horizontal: false, vertical: true)
        }
        if !busy { LinkButton(label: StayPage.pasteInstead, action: onPaste) }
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
