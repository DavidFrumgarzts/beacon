import SwiftUI

// A button that only fires after being held for `seconds`, so it can't go off in a pocket. Used for SOS.
// `label` draws it and is told how far the hold has come (0…1) so it can show a fill that grows.
// A short tap fires nothing; `onShortTap` lets the caller say "Keep holding to send".
// With VoiceOver a double tap activates it (the hold gesture is not possible there), and the hint says so.
// Haptics: a light tap when the hold starts, a firm one halfway, a warning buzz when it fires.
struct HoldButton<Label: View>: View {
    var seconds: Double = 1.5
    var voiceOverLabel: String
    var voiceOverHint: String = "Starts an SOS. Double tap to start."
    var action: () -> Void
    var onShortTap: () -> Void = {}
    @ViewBuilder var label: (_ progress: CGFloat, _ holding: Bool) -> Label

    @State private var progress: CGFloat = 0
    @State private var holding = false
    @State private var began: Date?
    @State private var halfway = 0
    @State private var fired = 0
    @State private var halfwayTimer: Task<Void, Never>?

    var body: some View {
        label(progress, holding)
            .onLongPressGesture(minimumDuration: seconds, maximumDistance: 60, perform: {
                holding = false
                began = nil
                progress = 0
                fire()
            }, onPressingChanged: { pressing in
                holding = pressing
                halfwayTimer?.cancel()
                if pressing {
                    began = Date()
                    withAnimation(.linear(duration: seconds)) { progress = 1 }
                    let wait = UInt64(seconds / 2 * 1_000_000_000)
                    halfwayTimer = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: wait)
                        if !Task.isCancelled && holding { halfway += 1 }
                    }
                } else {
                    // Let go early: nothing is sent, and she is told to keep holding.
                    if let began, Date().timeIntervalSince(began) < seconds * 0.9 { onShortTap() }
                    began = nil
                    withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
                }
            })
            .sensoryFeedback(.impact(weight: .light), trigger: holding) { _, now in now }
            .sensoryFeedback(.impact(weight: .medium), trigger: halfway)
            .sensoryFeedback(.warning, trigger: fired)
            .accessibilityElement()
            .accessibilityLabel(voiceOverLabel)
            .accessibilityHint(voiceOverHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { fire() }
    }

    private func fire() {
        fired += 1
        action()
    }
}
