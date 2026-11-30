import SwiftUI

// Where she's staying, opened from Home (More, or the house with no address saved yet): the saved place, with
// "Change address", or setup's own screen for typing one (StayStep) when there is none.
struct StayEditor: View {
    var onClose: () -> Void
    @State private var changing = BookingStore.saved == nil

    var body: some View {
        Group {
            if changing { StayStep(onNext: onClose, skipLabel: "Cancel") }
            else { BookingScreen(onBack: onClose, onChange: { changing = true }) }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
