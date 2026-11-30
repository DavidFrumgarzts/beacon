import SwiftUI

// After Send, and for as long as the SOS is on (Figma "09 SOS sent", with honest wording):
// what happened to the text and the live link, the text itself, what to do now ("For me"),
// a phrase to show someone nearby, when the last location update went out, and a quiet way to end it.
struct SosActiveScreen: View {
    @EnvironmentObject private var incident: IncidentEngine
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var sync: IncidentSync
    @EnvironmentObject private var city: CityService
    @EnvironmentObject private var packs: PackStore
    @EnvironmentObject private var location: LocationService
    @State private var confirmEnd = false

    var body: some View {
        let view = incident.view
        let ended = view.phase == .resolved
        let summary = SosPathWording.summarize(names: store.contacts.map(\.name), messages: incident.messages, link: sync.link)
        // Test mode on a real iPhone (debug build): don't say "simulator". See TestMode.swift.
        let deviceTest = incident.messages == .testMode && !TestMode.onSimulator && !store.contacts.isEmpty
        let headline = deviceTest ? "Test mode: no real texts" : summary.headline
        let lines = deviceTest ? ["Nothing was sent. Outside test mode, Messages opens here with this text ready for \(Names.join(store.contacts.map(\.name)))."] + summary.lines.dropFirst() : summary.lines
        ScrollView {
            VStack(spacing: 18) {
                // The map stays one tap away while the SOS is on.
                StatusMark(sent: summary.sent, ended: ended).padding(.top, 16).frame(maxWidth: .infinity)
                    .overlay(alignment: .topTrailing) {
                        if !ended {
                            Button { incident.onMap = true } label: {
                                Image(systemName: "map").font(.system(size: 18, weight: .semibold)).foregroundStyle(BeaconColors.text)
                                    .frame(width: 44, height: 44).pictureBox(22).contentShape(Circle())
                            }
                            .buttonStyle(.plain).accessibilityLabel("Map")
                        }
                    }
                Text(ended ? "SOS ended" : headline).style(.display).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 4) {
                    ForEach(ended ? [sync.link == .off ? "Beacon isn't sharing your location." : "Location sharing has stopped."] : lines, id: \.self) {
                        Text($0).style(.small).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if !ended && incident.messages == .cancelled { PrimaryButton(label: "Open Messages again") { incident.reopenMessages() } }

                if ended {
                    // The "it's over" text for her contacts. On an iPhone she sends it herself, from Messages.
                    if let text = incident.endedText, view.alertSent {
                        WhiteCard {
                            Text(view.testMode ? "\(TestMode.noTexts) Outside test mode this text opens in Messages, ready to send:" : "Tell your contacts. This text is ready in Messages:").style(.small)
                            Text(text).style(.small, color: BeaconColors.text).padding(.top, 6).textSelection(.enabled)
                        }
                        if !view.testMode {
                            SecondaryButton(label: "Open Messages again") { incident.reopenMessages() }
                        }
                    }
                    PrimaryButton(label: "Back to the map") { incident.reset() }
                } else {
                    // Figma "09": the text her people got, on a white card, right under the headline.
                    if !view.contactMessage.isEmpty {
                        WhiteCard(padding: 18) { Text(view.contactMessage).font(BeaconFonts.inter(15, weight: 400)).foregroundStyle(BeaconColors.text).lineSpacing(3).textSelection(.enabled) }
                    }
                    ForMeCard(view: view, onCall: { incident.callEmergency() }, onWalk: walk)
                    if let phrase = view.showNearby {
                        WhiteCard {
                            Text("Show someone nearby").style(.label)
                            Text(phrase.local).font(BeaconFonts.sora(26, weight: 700)).foregroundStyle(BeaconColors.text).padding(.top, 8)
                            if phrase.english != phrase.local { Text(phrase.english).style(.small) }
                        }
                    }
                    Text(locationLine(view)).style(.small).multilineTextAlignment(.center)
                    Button("I'm safe now, end SOS") { confirmEnd = true }
                        .font(TextLook.label.font).foregroundStyle(BeaconColors.textMuted).frame(minHeight: 48)
                }
            }
            .padding(.horizontal, BeaconSpacing.sheet).padding(.vertical, 16)
        }
        .scrollIndicators(.hidden)
        .confirmationDialog("End the SOS?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("Yes, I'm safe now") { incident.imOk() }
            Button("Keep the SOS on", role: .cancel) {}
        } message: {
            Text("\(sync.link == .off ? "Beacon" : "Location sharing stops, and Beacon") opens Messages so you can tell your contacts it is over.")
        }
    }

    // "Walk to …": the map opens with the walk there, around the areas to avoid. The SOS stays on.
    private func walk(_ pick: SafePlacePicker.Pick) {
        let here = location.lastFix?.point ?? incident.view.lastFix?.point
        CityLookState.shared.look = nil
        incident.onMap = true
        Task {
            await city.showWay(to: pick.place.name, at: GeoPoint(lat: pick.place.lat, lng: pick.place.lng), from: here,
                               packZones: packs.pack.zones, online: AppServices.shared.network.isOnline)
        }
    }

    // When the last location update really left the phone, how old the newest fix is, or that there is none.
    private func locationLine(_ view: IncidentViewState) -> String {
        var parts: [String] = []
        if let sent = view.lastUpdateSentAtMillis { parts.append("Last location update sent \(Clock.timeText(sent)).") }
        if view.pointsWaiting > 0 { parts.append("\(view.pointsWaiting) location \(view.pointsWaiting == 1 ? "point" : "points") saved on your phone, waiting for signal.") }
        if let fix = view.lastFix { parts.append("Your position was read \(Clock.ageText(fix.takenAtMillis)).") } else { parts.append("No GPS fix yet.") }
        return parts.joined(separator: " ")
    }
}

// The round mark at the top: a tinted circle with the picture look's dark outline. A green tick once she
// pressed send in Messages, an amber clock while nothing has gone out, grey once the SOS has ended.
// The headline under it says exactly what happened (an iPhone can't confirm delivery, so it says "Sent").
private struct StatusMark: View {
    var sent: Bool
    var ended: Bool

    var body: some View {
        let tint = ended ? BeaconColors.textMuted : sent ? BeaconColors.green : BeaconColors.amber
        let fill = ended ? BeaconColors.surfaceAlt : sent ? BeaconColors.greenTint : BeaconColors.amberTint
        ZStack {
            Circle().fill(fill).frame(width: 92, height: 92)
            Circle().strokeBorder(BeaconColors.text, lineWidth: PictureLook.outline).frame(width: 92, height: 92)
            Image(systemName: ended || sent ? "checkmark" : "clock").font(.system(size: 40, weight: .bold)).foregroundStyle(tint)
        }
        .accessibilityHidden(true)
    }
}
