import SwiftUI

// "AI in Beacon" (Figma "iPhone · AI in Beacon"): whether Apple's model can run on this iPhone, the last
// 20 answers with where each one really ran (what Firebase AI Logic reported), and how each feature decides
// where it runs. Nothing here leaves the phone; no question or answer is kept.
struct AiInBeaconScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var entries = AiLog.entries

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(title: "AI in Beacon") { dismiss() }
                OnDeviceCard(status: AiModels.onDevice, cloudReady: FirebaseSetup.aiApp != nil)
                lastAnswers
                howEachDecides
            }
            .padding(.horizontal, BeaconSpacing.sheet).padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .background(BeaconColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onReceive(NotificationCenter.default.publisher(for: AiLog.changed)) { _ in entries = AiLog.entries }
    }

    private var lastAnswers: some View {
        WhiteCard {
            Text("Last answers").style(.heading).padding(.bottom, 8)
            if entries.isEmpty {
                Text("No AI answers on this iPhone yet. Ask Beacon something first.").style(.small).padding(.vertical, 6)
            }
            ForEach(Array(entries.enumerated()), id: \.offset) { index, entry in
                if index > 0 { Rectangle().fill(BeaconColors.border).frame(height: PictureLook.outline) }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AiFeatures.named(entry.feature)?.name ?? "AI answer").style(.label)
                        Text(AiLogWording.when(entry.at)).style(.small)
                    }
                    Spacer(minLength: 0)
                    InferenceBadge(ranOnDevice: entry.source.map { $0 == "on_device" }, noAiLabel: "Saved rules")
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
            }
            Text("Kept on this iPhone only. Questions and answers are not stored.").style(.small).padding(.top, 4)
        }
    }

    private var howEachDecides: some View {
        WhiteCard {
            VStack(alignment: .leading, spacing: 14) {
                Text("How each feature decides").style(.heading)
                ForEach(AiFeatures.all) { feature in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(feature.name).style(.label)
                        Text(feature.mode.words).style(.small, color: BeaconColors.text)
                        Text(feature.why).style(.small)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

// Is Apple's model ready on this iPhone? Said honestly, including the simulator and a build with no cloud AI.
private struct OnDeviceCard: View {
    var status: OnDeviceStatus
    var cloudReady: Bool

    var body: some View {
        WhiteCard {
            HStack(alignment: .top, spacing: 12) {
                IconTile(systemName: "iphone", tint: status == .ready ? BeaconColors.green : BeaconColors.amber,
                         background: status == .ready ? BeaconColors.greenTint : BeaconColors.amberTint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("On this iPhone").style(.label)
                    Text(AiLogWording.onDevice(status, cloudReady: cloudReady)).style(.small).fixedSize(horizontal: false, vertical: true)
                    if !cloudReady {
                        Text("Cloud AI isn't set up in this build, so Beacon's saved rules answer.").style(.small).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                    }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

// Words for the "AI in Beacon" screen.
enum AiLogWording {
    // Only promises the cloud when this build has it (cloudReady); otherwise the card's next line says so.
    static func onDevice(_ status: OnDeviceStatus, cloudReady: Bool = true) -> String {
        let fallback = cloudReady ? ", so answers come from the cloud." : "."
        switch status {
        case .ready: return "Apple Intelligence is ready. Answers work with no signal."
        case .turnedOff: return "Apple Intelligence is off. Turn it on in Settings for answers with no signal."
        case .downloading: return cloudReady ? "Apple Intelligence is still downloading. Until it's done, answers come from the cloud." : "Apple Intelligence is still downloading."
        case .notSupported: return "This iPhone has no Apple Intelligence" + fallback + " Private features use Beacon's plain rules instead."
        case .simulator: return cloudReady ? "The simulator can answer on device if this Mac supports Apple Intelligence. Otherwise answers come from the cloud." : "This build can't use Apple's on-device model in the simulator."
        }
    }

    // "Today, 9:41 PM", "Yesterday, 11:05 PM", "Nov 27, 9:41 PM".
    static func when(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let time = DateFormatter()
        time.locale = Locale(identifier: "en_US"); time.timeZone = calendar.timeZone; time.dateFormat = "h:mm a"
        if calendar.isDate(date, inSameDayAs: now) { return "Today, \(time.string(from: date))" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday, \(time.string(from: date))"
        }
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US"); day.timeZone = calendar.timeZone; day.dateFormat = "MMM d"
        return "\(day.string(from: date)), \(time.string(from: date))"
    }
}

// The back arrow and the screen's title on one line (the new screens' header).
struct ScreenHeader: View {
    var title: String
    var onBack: () -> Void

    var body: some View {
        // The arrow sits level with the title's first line, also when a long title wraps.
        HStack(alignment: .top, spacing: 8) {
            BackButton(action: onBack)
            Text(title).style(.title).fixedSize(horizontal: false, vertical: true).padding(.top, 6).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
    }
}
