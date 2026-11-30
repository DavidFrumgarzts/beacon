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
    @State private var testLink: String?   // test mode never opens Messages, so the link can be copied instead
    @State private var compose: ComposeRequest?
    @State private var confirmOff = false

    private var linkSent: Bool { sync.familyLinkSentAt != nil }
    private var names: String { Names.join(store.contacts.map(\.name)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BeaconSpacing.stack) {
                ScreenHeader(title: "Family") { dismiss() }
                shareCard
                pauseRow
                // Like the website: a list shows once there is something in it.
                if !answering.answers.isEmpty {
                    Text("Answers sent").style(.heading).padding(.top, 4)
                    answersList
                }
                if !alerts.log.isEmpty || !alerts.queue.isEmpty {
                    Text("Alerts sent").style(.heading).padding(.top, 4)
                    alertsList
                }
            }
            .padding(.horizontal, BeaconSpacing.sheet).padding(.top, 4).padding(.bottom, 24)
        }
        .background(BeaconColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .alert("Beacon", isPresented: .constant(popup != nil), actions: {
            if let link = testLink { Button("Copy link") { UIPasteboard.general.string = link; testLink = nil; popup = nil } }
            Button("OK") { testLink = nil; popup = nil }
        }, message: { Text(popup ?? "") })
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
                     ? "Sent to \(names). Beacon answers with where you are, locked so only they can read it, and alerts them after an SOS or if you walk into an area marked dangerous."
                     : "Beacon answers by itself with where you are, locked so only they can read it. They also get an alert after an SOS or if you walk into an area marked dangerous.")
                    .style(.body).fixedSize(horizontal: false, vertical: true)
                PrimaryButton(label: linkSent ? "Send the link again" : "Send them the link", action: sendLink)
                if linkSent {
                    LinkButton(label: "Turn off their link", color: BeaconColors.primary) { confirmOff = true }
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
            .toggleStyle(PictureToggleStyle())
            .accessibilityHint("While paused, Beacon answers that you paused check-ins")
        }
    }

    // ---- The logs ----
    @ViewBuilder private var answersList: some View {
        ForEach(answering.answers) { answer in
            WhiteCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center) {
                        Text("\(answer.who) asked at \(Clock.timeText(answer.askedAt))").style(.label).lineLimit(2)
                        Spacer(minLength: 8)
                    }
                    Text(answer.text).style(.inter(15, 400, .subheadline)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var alertsList: some View {
        WhiteCard {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(alerts.queue) { item in alertRow(item.kind, "\(Clock.timeText(item.at)) · Waiting for signal") }
                ForEach(alerts.log) { sent in alertRow(sent.kind, "\(Clock.timeText(sent.at)) · \(sent.status)") }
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
        switch FamilyLinkText.make() {
        case .problem(let why): popup = why
        case .text(let text):
            if incident.testMode {
                sync.familyLinkSentAt = Date()
                testLink = text.split(separator: " ").last.map(String.init) // the text ends with the link
                popup = "\(TestMode.noTexts) The text would be:\n\n\(text)"
            } else if incident.canSendText() {
                compose = ComposeRequest(kind: .checkIn, recipients: store.contacts.map(\.phone), body: text)
            } else {
                popup = "This device can't send texts."
            }
        }
    }
}
