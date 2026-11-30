import SwiftUI

// The app's one way to show a description: the basics always, the description in place when she asks for it.
// - `tapRow: true`: tapping the row does nothing else, so the whole row opens it.
// - `tapRow: false`: the row already does something (its own button), so only the ⓘ beside it opens the description.
// Never put in `details`: warnings about red areas, errors, SOS or alert status, emergency numbers, what people with
// her link can see, what a permission is for, or anything else she needs in an emergency.
struct WithDetails<Row: View, Details: View>: View {
    var about: String              // for VoiceOver: "Scan" is read as "About Scan"
    var tapRow = false
    @ViewBuilder var row: () -> Row
    @ViewBuilder var details: () -> Details

    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if tapRow {
                Button(action: toggle) {
                    HStack(spacing: 4) {
                        row().frame(maxWidth: .infinity, alignment: .leading)
                        icon.accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows or hides the description")
                .accessibilityValue(open ? "Open" : "Closed")
            } else {
                HStack(spacing: 4) {
                    row().frame(maxWidth: .infinity, alignment: .leading)
                    Button(action: toggle) { icon }
                        .buttonStyle(.plain)
                        .accessibilityLabel("About \(about)")
                        .accessibilityValue(open ? "Open" : "Closed")
                }
            }
            if open {
                details().frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
        }
    }

    private var icon: some View {
        Image(systemName: open ? "info.circle.fill" : "info.circle")
            .font(.system(size: 18, weight: .medium)).foregroundStyle(BeaconColors.textMuted)
            .frame(width: BeaconSize.minTap, height: BeaconSize.minTap).contentShape(Rectangle())
    }

    private func toggle() {
        if reduceMotion { open.toggle() } else { withAnimation(.easeOut(duration: 0.15)) { open.toggle() } }
    }
}

// For a plain text description.
extension WithDetails where Details == DetailsText {
    init(about: String, text: String, tapRow: Bool = false, @ViewBuilder row: @escaping () -> Row) {
        self.init(about: about, tapRow: tapRow, row: row) { DetailsText(text: text) }
    }
}

struct DetailsText: View {
    var text: String
    var body: some View { Text(text).style(.small).fixedSize(horizontal: false, vertical: true) }
}
