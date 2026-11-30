import SwiftUI
import UIKit

// Setup's people step, as on the website (`people()` in web/live/js/onboard.js): the family picture on a green
// tint, and one question per screen: her first name, who should hear from her, their number. Then "Your people":
// who is added, the family link to text or copy, Continue, and "Add another person".
// The picture gives a small bounce each time a person is added. Words and order: Logic/PeoplePage.swift.
// "Choose from contacts" is iOS's own picker: Beacon gets only the person she picks.
struct PeopleStep: View {
    var onNext: () -> Void

    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var sync: IncidentSync
    @EnvironmentObject private var incident: IncidentEngine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var question: PeopleQuestion?    // nil until the screen shows; then PeoplePage.first
    @State private var typed = ""
    @State private var their = ""                   // the person being added
    @State private var note = ""                    // why the answer wasn't taken
    @State private var cheer = 0
    @State private var picking = false
    @State private var linkNote = ""                // under the family card: why there is no link
    @State private var copied = false
    @State private var popup: String?
    @State private var compose: ComposeRequest?
    @FocusState private var focused: Bool

    private var now: PeopleQuestion { question ?? PeoplePage.first(name: store.profile.name, contacts: store.contacts.count) }

    var body: some View {
        let q = now
        PicturePage(tint: PeoplePage.tint, imageName: PeoplePage.imageName, description: PeoplePage.description, compact: focused, cheer: cheer) {
            VStack(alignment: .leading, spacing: 0) {
                PictureHeadline(text: PeoplePage.title(q, their: their))
                VStack(alignment: .leading, spacing: 10) {
                    if q == .list { list } else { ask(q) }
                }
                .padding(.top, 20)
            }
            .id(q)
            // Each new question slides in from the right, as on the website.
            .transition(reduceMotion ? .identity : .asymmetric(insertion: .opacity.combined(with: .offset(x: 18)), removal: .identity))
        }
        .sensoryFeedback(.success, trigger: cheer)
        .onAppear { if question == nil { go(now, animated: false) } }
        .onChange(of: store.contacts.count) { if store.contacts.isEmpty && now == .list { go(.who) } }   // the last one was removed
        // The phone keypad has no return key, so the keyboard gets a Done key of its own.
        .toolbar {
            if now == .phone {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = false }.beaconFont(.label)
                }
            }
        }
        .sheet(isPresented: $picking) { ContactPicker(onPick: picked).ignoresSafeArea() }
        .sheet(item: $compose) { request in
            MessageComposer(request: request) { outcome in
                if outcome == .sent { sync.familyLinkSentAt = Date() }
                compose = nil
            }
            .ignoresSafeArea()
        }
        .alert("Beacon", isPresented: .constant(popup != nil), actions: { Button("OK") { popup = nil } }, message: { Text(popup ?? "") })
    }

    // MARK: One question

    @ViewBuilder private func ask(_ q: PeopleQuestion) -> some View {
        TextField(PeoplePage.placeholder(q), text: $typed)
            .beaconFont(.body).foregroundStyle(BeaconColors.text)
            .textContentType(q == .me ? .givenName : q == .phone ? .telephoneNumber : .name)
            .keyboardType(q == .phone ? .phonePad : .default)
            .autocorrectionDisabled().submitLabel(.next)
            .focused($focused).onSubmit(submit)
            .fieldBox()
            .accessibilityLabel(PeoplePage.fieldLabel(q))
        if !note.isEmpty { Text(note).style(IntroLook.note, color: BeaconColors.text).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 2) }
        PrimaryButton(label: PeoplePage.button(q, their: their), action: submit)
        if q == .who { SecondaryButton(label: PeoplePage.pick) { picking = true } }
        if let back = PeoplePage.back(q) { LinkButton(label: PeoplePage.back) { go(back) } }
    }

    private func submit() {
        let q = now, answer = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = PeoplePage.problem(q, answer: answer) { return say(problem) }
        switch q {
        case .me: store.profile.name = answer; go(PeoplePage.afterName(contacts: store.contacts.count))
        case .who: their = answer; go(.phone)
        case .phone: add(their, answer)
        case .list: break
        }
    }

    private func add(_ name: String, _ phone: String) {
        store.contacts.append(TrustedContact(name: name.trimmingCharacters(in: .whitespacesAndNewlines), phone: PhoneNumber.clean(phone)))
        their = ""
        cheer += 1
        focused = false
        go(.list)
    }

    // A picked number with a country code is added straight away; another goes to the number question so she can add the code.
    private func picked(_ name: String, _ phone: String) {
        if PhoneNumber.isValid(phone) { return add(name, phone) }
        their = name
        go(.phone)
        typed = phone
        if let problem = PeoplePage.problem(.phone, answer: phone) { say(problem) }
    }

    private func go(_ next: PeopleQuestion, animated: Bool = true) {
        let typing = focused
        note = ""; linkNote = ""; copied = false
        typed = next == .me ? store.profile.name : next == .who ? their : ""
        if animated && !reduceMotion { withAnimation(.easeOut(duration: 0.32)) { question = next } } else { question = next }
        // The field is a new one for each question: give it the keyboard back if she was typing.
        if typing && next != .list {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 80_000_000)
                focused = true
            }
        }
    }

    private func say(_ words: String) {
        note = words
        AccessibilityNotification.Announcement(words).post()
    }

    // MARK: Your people

    private static let tints: [(letter: Color, tile: Color)] = [
        (BeaconColors.primary, BeaconColors.primaryTint), (BeaconColors.amber, BeaconColors.amberTint), (BeaconColors.green, BeaconColors.greenTint),
    ]

    @ViewBuilder private var list: some View {
        ForEach(Array(store.contacts.enumerated()), id: \.element.id) { index, contact in
            let tint = Self.tints[index % Self.tints.count]
            HStack(spacing: 12) {
                Text(contact.initial).font(BeaconFonts.inter(17, weight: 600)).foregroundStyle(tint.letter)
                    .frame(width: 40, height: 40).background(tint.tile, in: RoundedRectangle(cornerRadius: BeaconRadius.smallTile, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(contact.name).style(.label).lineLimit(1)
                    Text(contact.phone).style(.small).monospacedDigit().lineLimit(1)
                }
                Spacer(minLength: 0)
                LinkButton(label: PeoplePage.remove, color: BeaconColors.textMuted) { store.contacts.removeAll { $0 == contact } }
                    .accessibilityLabel("Remove \(contact.name)")
            }
            .padding(.leading, 12).padding(.trailing, 14).padding(.vertical, 6)
            .pictureBox(BeaconRadius.card)
        }
        VStack(alignment: .leading, spacing: 8) {
            Text(PeoplePage.familyTitle(store.contacts.map(\.name))).style(.label).fixedSize(horizontal: false, vertical: true)
            if !linkNote.isEmpty { Text(linkNote).style(.small).fixedSize(horizontal: false, vertical: true) }
            SecondaryButton(label: PeoplePage.textLink, fill: BeaconColors.background, action: textLink)
            LinkButton(label: copied ? PeoplePage.copied : PeoplePage.copyLink, action: copyLink)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pictureBox(BeaconRadius.card)
        PrimaryButton(label: PeoplePage.button(.list), enabled: OnboardingSteps.canContinue(.contacts, contactCount: store.contacts.count), action: onNext)
        SecondaryButton(label: PeoplePage.more) { go(.who) }
    }

    // Opens Messages with the link for everyone on the list. In test mode it shows the text instead.
    private func textLink() {
        switch FamilyLinkText.make() {
        case .problem(let why): linkNote = why
        case .text(let text):
            linkNote = ""
            if incident.testMode {
                sync.familyLinkSentAt = Date()
                popup = "\(TestMode.noTexts) The text would be:\n\n\(text)"
            } else if incident.canSendText() {
                compose = ComposeRequest(kind: .checkIn, recipients: store.contacts.map(\.phone), body: text)
            } else {
                linkNote = "This device can't send texts."
            }
        }
    }

    private func copyLink() {
        switch FamilyLinkText.make() {
        case .problem(let why): linkNote = why
        case .text(let text):
            linkNote = ""
            UIPasteboard.general.string = text
            copied = true
        }
    }
}
