import SwiftUI

// The words on Home's hotel card (Figma "Booking 01"): an offer to check a hotel, or the saved one.
struct HotelCardText: Equatable {
    var title: String
    var detail: String
    var action: String

    @MainActor static func now() -> HotelCardText {
        if let saved = BookingStore.saved {
            return HotelCardText(title: saved.booking.hotel, detail: saved.warning.text, action: "See")
        }
        return HotelCardText(title: "Traveling? Check your hotel", detail: "The nearest hospital and the drive there", action: "Check")
    }
}

// One card on Home's sheet that opens "Check your hotel".
struct HotelCard: View {
    var text: HotelCardText
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            WhiteCard(padding: 14) {
                HStack(spacing: 12) {
                    IconCircle(systemName: "bed.double")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(text.title).style(.label).lineLimit(2)
                        Text(text.detail).style(.small).lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    Text(text.action).style(.label, color: BeaconColors.primary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens Check your hotel")
    }
}
