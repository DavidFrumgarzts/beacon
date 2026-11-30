import SwiftUI

// Family (Figma page "iPhone · Family & alerts", frames "Family 01 Link sent" and "Family 02 First time"):
// send trusted people their family link, pause the answers, and see every answer and alert that went out.
struct FamilyScreen: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var packs: PackStore
    @EnvironmentObject private var sync: IncidentSync
    @EnvironmentObject private var incident: IncidentEngine
    @EnvironmentObject private var answering: FamilyAnswering
    @EnvironmentObject private var alerts: FamilyAlerts
    @State private var popup: String?
    @State private var compose: ComposeRequest?
    @State private var confirmOff = false

    private var linkSent: Bool { sync.familyLinkSentAt != nil }
    private var names: String { Names.join(store.contacts.map(\.name)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BeaconSpacing.stack) {
                BackButton { dismiss() }
                Text("Family").style(.title)
                shareCard
                pauseRow
                Text("Answers sent").style(.heading).padding(.top, 4)
                answersList
                Text("Alerts sent").style(.heading).padding(.top, 4)
                alertsList
            }
            .padding(.horizontal, BeaconSpacing.sheet).padding(.top, 4).padding(.bottom, 24)
        }
        .background(BeaconColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .alert("Beacon", isPresented: .constant(popup != nil), actions: { Button("OK") { popup = nil } }, message: { Text(popup ?? "") })
        .confirmationDialog("Turn off their link?", isPresented: $confirmOff, titleVisibility: .visible) {
            Button("Turn off their link", role: .destructive) { sync.turnOffFamilyLink(); AppServices.shared.family.linkChanged() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("The link stops working for everyone. You can send a new one.") }
        .sheet(item: $compose) { request in
            MessageComposer(request: request) { outcome in
                if outcome == .sent { sync.familyLinkSentAt = Date() }
                compose = nil
            }
            .ignoresSafeArea()
        }
    }

    // ---- The share card ----
    private var shareCard: some View {
        WhiteCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    IconTile(systemName: "person.2")
                    Text("They can ask how you are").style(.heading)
                }
                Text(linkSent
                     ? "Sent to \(names). Beacon answers with where you are, locked so only they can read it."
                     : "Beacon answers by itself with where you are, locked so only they can read it. They also get an alert if you send an SOS.")
                    .style(.body).fixedSize(horizontal: false, vertical: true)
                PrimaryButton(label: linkSent ? "Send the link again" : "Send them the link", action: sendLink)
                if linkSent {
                    Button { confirmOff = true } label: {
                        Text("Turn off their link").style(.label, color: BeaconColors.primary).frame(minHeight: BeaconSize.minTap).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var pauseRow: some View {
        WhiteCard(padding: 12) {
            Toggle(isOn: $answering.paused) {
                HStack(spacing: 14) {
                    IconTile(systemName: "pause.circle", tint: BeaconColors.amber, background: BeaconColors.amberTint)
                    Text("Pause answers").style(.label)
                }
            }
            .tint(BeaconColors.primary)
            .padding(.trailing, 4)
            .accessibilityHint("While paused, Beacon answers that you paused check-ins")
        }
    }

    // ---- The logs ----
    @ViewBuilder private var answersList: some View {
        if answering.answers.isEmpty {
            Text("When they ask, you see each answer here.").style(.small)
        } else {
            ForEach(answering.answers) { answer in
                WhiteCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .center) {
                            Text("\(answer.who) asked at \(Clock.timeText(answer.askedAt))").style(.label).lineLimit(2)
                            Spacer(minLength: 8)
                            InferenceBadge(ranOnDevice: answer.source == "on_device" ? true : nil)
                        }
                        Text(answer.text).style(.inter(15, 400, .subheadline)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private var alertsList: some View {
        if alerts.log.isEmpty && alerts.queue.isEmpty {
            Text("Beacon alerts them by itself after an SOS or if you walk into an area marked dangerous.").style(.small)
        } else {
            WhiteCard {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(alerts.queue) { item in alertRow(item.kind, "\(Clock.timeText(item.at)) · Waiting for signal") }
                    ForEach(alerts.log) { sent in alertRow(sent.kind, "\(Clock.timeText(sent.at)) · \(sent.status)") }
                }
            }
        }
    }

    private func alertRow(_ kind: FamilyAlerts.Kind, _ line: String) -> some View {
        HStack(spacing: 14) {
            switch kind {
            case .sos: IconTile(systemName: "exclamationmark.triangle", tint: BeaconColors.red, background: BeaconColors.redTint)
            case .danger: IconTile(systemName: "mappin.and.ellipse", tint: BeaconColors.amber, background: BeaconColors.amberTint)
            case .still: IconTile(systemName: "figure.stand", tint: BeaconColors.amber, background: BeaconColors.amberTint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.what).style(.label).fixedSize(horizontal: false, vertical: true)
                Text(line).style(.small).monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    // ---- Send the link ----
    private func sendLink() {
        guard !store.contacts.isEmpty else { popup = "Add someone first."; return }
        let name = store.profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let here = AppServices.shared.help(at: AppServices.shared.location.lastFix?.point).pack
        switch sync.makeFamilyLink(name: name, city: here.city, country: here.country) {
        case .off: popup = "This phone isn't connected to Beacon's server yet, so there is no link to send."
        case .needsConnection: popup = "Beacon needs a connection once to make the link."
        case .ready(let link):
            AppServices.shared.family.linkChanged()
            let who = name.isEmpty ? "I" : name, verb = name.isEmpty ? "am" : "is"
            let text = "\(who) added you to Beacon. Open this to see how \(who) \(verb) any time, and tap \"Get alerts on this phone\": \(link)"
            if incident.testMode {
                sync.familyLinkSentAt = Date()
                popup = "\(TestMode.noTexts) The text would be:\n\n\(text)"
            } else if incident.canSendText() {
                compose = ComposeRequest(kind: .checkIn, recipients: store.contacts.map(\.phone), body: text)
            } else {
                popup = "This device can't send texts."
            }
        }
    }
}
