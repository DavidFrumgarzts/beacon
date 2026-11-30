import SwiftUI

// People: her name, the link, and the people who get her SOS. Nothing else. A person's number shows when she taps
// them, and the form shows when she taps "Add person". The ⋯ menu pauses location sharing or turns the link off.
struct FamilyScreen: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var sync: IncidentSync
    @EnvironmentObject private var answering: FamilyAnswering
    @EnvironmentObject private var alerts: FamilyAlerts
    @State private var popup: String?
    @State private var share: ShareRequest?
    @State private var confirmOff = false
    @State private var open: TrustedContact.ID?   // the person whose number is showing
    @State private var adding = false
    @State private var picking = false
    @State private var name = ""
    @State private var phone = ""
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BeaconSpacing.stack) {
                ScreenHeader(title: "People") { dismiss() }
                    .overlay(alignment: .trailing) { menu }
                field("Your first name", text: $store.profile.name).textContentType(.givenName)
                PrimaryButton(label: "Share your link", action: sendLink)
                // Always-on sharing is said in one line, next to the link that turns it on.
                Text(answering.paused ? "Location sharing is paused." : "Anyone with your link can see where you are at any time.")
                    .style(.small).fixedSize(horizontal: false, vertical: true)
                ForEach(store.contacts) { person($0) }
                SecondaryButton(label: "Choose from contacts") { picking = true }
                if adding { form } else { SecondaryButton(label: "Add person") { adding = true; typing = true } }
                // Whether the last alert really reached anyone.
                if let waiting = alerts.queue.first {
                    Text("Waiting for internet: \(waiting.kind.what)").style(.small).fixedSize(horizontal: false, vertical: true)
                } else if let last = alerts.log.first {
                    Text("Last alert, \(Clock.timeText(last.at)): \(last.kind.what). \(last.status).").style(.small).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, BeaconSpacing.sheet).padding(.top, 4).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(BeaconColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        // The phone keypad has no return key, so the keyboard gets a Done key of its own.
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { typing = false }.beaconFont(.label)
            }
        }
        .alert("Beacon", isPresented: .constant(popup != nil), actions: { Button("OK") { popup = nil } }, message: { Text(popup ?? "") })
        .confirmationDialog("Turn off your link?", isPresented: $confirmOff, titleVisibility: .visible) {
            Button("Turn off your link", role: .destructive) { sync.turnOffFamilyLink(); AppServices.shared.family.linkChanged() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It stops working for everyone, and they stop getting your location and alerts. You can share a new one.") }
        .sheet(isPresented: $picking) {
            ContactPicker { pickedName, pickedPhone in
                // A number with a country code is added at once; another opens the form so she can add the code.
                if PhoneNumber.isValid(pickedPhone) { add(pickedName, pickedPhone) } else { name = pickedName; phone = pickedPhone; adding = true }
            }
            .ignoresSafeArea()
        }
        .background {
            Color.clear.sheet(item: $share) { request in
                ShareSheet(request: request) { shared in
                    if shared { sync.familyLinkSentAt = Date() }
                    share = nil
                }
                .ignoresSafeArea()
            }
        }
    }

    private var menu: some View {
        Menu {
            Button(answering.paused ? "Resume location sharing" : "Pause location sharing", systemImage: answering.paused ? "play" : "pause") { answering.paused.toggle() }
            if sync.tripCreated { Button("Turn off your link", systemImage: "link", role: .destructive) { confirmOff = true } }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 18, weight: .semibold)).foregroundStyle(BeaconColors.text)
                .frame(width: BeaconSize.minTap, height: BeaconSize.minTap).contentShape(Rectangle())
        }
        .accessibilityLabel("Location sharing and link")
    }

    private func person(_ contact: TrustedContact) -> some View {
        let isOpen = open == contact.id
        return VStack(alignment: .leading, spacing: 4) {
            Button { withAnimation(.easeOut(duration: 0.15)) { open = isOpen ? nil : contact.id } } label: {
                HStack {
                    Text(contact.name).style(.label).lineLimit(1)
                    Spacer(minLength: 8)
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(BeaconColors.textMuted).accessibilityHidden(true)
                }
                .frame(minHeight: BeaconSize.minTap).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "Open" : "Closed")
            if isOpen {
                HStack {
                    Text(contact.phone).style(.small).monospacedDigit().textSelection(.enabled)
                    Spacer(minLength: 8)
                    LinkButton(label: "Remove", color: BeaconColors.red) { store.contacts.removeAll { $0 == contact } }
                        .accessibilityLabel("Remove \(contact.name)")
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .pictureBox(BeaconRadius.card)
    }

    @ViewBuilder private var form: some View {
        field("Their name, e.g. Mom", text: $name)
        field("Phone with country code, e.g. +972…", text: $phone).keyboardType(.phonePad)
        if !phone.isEmpty && !PhoneNumber.isValid(phone) {
            Text("Use the full number with country code, like +12025550101.").style(.small, color: BeaconColors.red)
        }
        SecondaryButton(label: "Add", enabled: !name.isBlank && PhoneNumber.isValid(phone)) { add(name, phone) }
        LinkButton(label: "Cancel", color: BeaconColors.textMuted) { closeForm() }
    }

    private func add(_ name: String, _ phone: String) {
        store.contacts.append(TrustedContact(name: name.trimmingCharacters(in: .whitespacesAndNewlines), phone: PhoneNumber.clean(phone)))
        closeForm()
    }

    private func closeForm() { name = ""; phone = ""; adding = false; typing = false }

    private func field(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text).beaconFont(.body).foregroundStyle(BeaconColors.text).autocorrectionDisabled().focused($typing).fieldBox()
    }

    private func sendLink() {
        guard !store.contacts.isEmpty else { popup = "Add someone first."; return }
        switch FamilyLinkText.make() {
        case .problem(let why): popup = why
        case .text(let text): share = ShareRequest(text: text)
        }
    }
}
