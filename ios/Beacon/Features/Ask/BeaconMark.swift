import SwiftUI

// Beacon's face in the chat (web/live ".chatlogo"): the lighthouse mark, 48 pt with rounded corners.
// While Beacon is working on an answer it fades gently to 45% and back, once a second. Reduce Motion: it stays still.
struct BeaconMark: View {
    var thinking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        Image("beacon_mark").resizable().frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(dim ? 0.45 : 1)
            .frame(height: BeaconSize.minTap + 8)
            .onChange(of: thinking, initial: true) { pulse(thinking) }
            .accessibilityLabel("Beacon")
            .accessibilityValue(thinking ? "Answering" : "")
    }

    private func pulse(_ on: Bool) {
        if on && !reduceMotion {
            withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) { dim = true }
        } else {
            withAnimation(.easeInOut(duration: 0.2)) { dim = false }
        }
    }
}
