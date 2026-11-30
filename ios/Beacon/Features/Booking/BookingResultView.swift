import SwiftUI

// The result of a booking check (Figma "Booking 04" and "05"): the hotel and dates with where the AI ran,
// the nearest hospital and the drive (amber when it is more than 30 minutes), the area check (red only when
// the hotel is inside an area to avoid), and the police and ambulance numbers for where she is.
struct BookingResultView: View {
    var result: BookingCheck
    var pack: SafetyPack
    var researched: [AvoidArea]   // the areas to avoid found for `city`, the city she is in (Any city)
    var city: String
    var phoneCountry: String

    @Environment(\.openURL) private var openURL

    var body: some View {
        let b = result.booking
        let w = result.warning
        let exact = result.exact == true
        let typed = result.typed == true   // an address she typed: no booking was read, so no dates and no AI badge
        let area = HotelArea.check(result.hotelPoint, pack: pack, researched: researched, city: city)
        let areaWords = HotelArea.words(area, hotelCity: b.city)
        let numbers = EmergencyNumbers.here(phone: phoneCountry, booking: result.countryCode)
        let numbersCountry = phoneCountry.isEmpty ? result.countryCode : phoneCountry

        Text(b.hotel).style(.title).fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)

        ResultRow(icon: typed ? "house" : "bed.double", tint: BeaconColors.primary, tile: BeaconColors.primaryTint,
                  title: typed ? StayPage.resultDetail : b.cityLine, detail: typed ? (b.cityLine.isEmpty ? nil : b.cityLine) : b.checkIn.isEmpty ? nil : Booking.when(b)) {
            if !typed { InferenceBadge(ranOnDevice: result.ranOnDevice, noAiLabel: "No AI: plain reading").padding(.top, 6) }
        }

        ResultRow(icon: w.warn ? "exclamationmark" : w.unknown ? "cross" : "checkmark",
                  tint: w.warn ? BeaconColors.amber : w.unknown ? BeaconColors.textMuted : BeaconColors.green,
                  tile: w.warn ? BeaconColors.amberTint : w.unknown ? BeaconColors.surfaceAlt : BeaconColors.greenTint,
                  title: w.text, detail: nil) {
            hospitalLine
            if !exact { Text(StayPage.notExact(city: b.city)).style(.small).fixedSize(horizontal: false, vertical: true) }
        }

        // Only a real street can be in or out of an area: never "Not in an area to avoid" for the middle of a town.
        if !exact {
            ResultRow(icon: "map", tint: BeaconColors.textMuted, tile: BeaconColors.surfaceAlt, title: "Areas to avoid not checked", detail: typed ? StayPage.needsStreet : "Beacon needs your hotel's street for this.")
        } else { switch area {
        case .inside(let zone):
            let avoid = zone.level == .avoid
            ResultRow(icon: "exclamationmark", tint: avoid ? BeaconColors.red : BeaconColors.amber, tile: avoid ? BeaconColors.redTint : BeaconColors.amberTint, title: areaWords.title, detail: areaWords.detail)
        case .outside:
            ResultRow(icon: "checkmark", tint: BeaconColors.green, tile: BeaconColors.greenTint, title: areaWords.title, detail: areaWords.detail)
        case .noAreas:
            ResultRow(icon: "map", tint: BeaconColors.textMuted, tile: BeaconColors.surfaceAlt, title: areaWords.title, detail: nil)
        } }

        ResultRow(icon: "phone", tint: BeaconColors.primary, tile: BeaconColors.primaryTint,
                  title: "Police \(numbers.police) · Ambulance \(numbers.ambulance)",
                  detail: numbers.known ? "For \(countryName(numbersCountry)). They change to where you are." : "112 works from most mobile phones. Not checked for this country.")

        Text(result.sample ? "This was the sample, so nothing was saved." : "Saved on this iPhone, so it works with no signal.")
            .style(.small).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var hospitalLine: some View {
        let count = Booking.hospitalCount(result.hospitalCount)
        if let nearest = result.nearest, let link = BookingFlow.mapsLink(from: result.at, to: nearest.at) {
            Button { openURL(link) } label: {
                (Text("\(count) · ").foregroundStyle(BeaconColors.textMuted) + Text("Drive there in Maps").foregroundStyle(BeaconColors.primary))
                    .style(.small).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens Apple Maps with the drive to \(nearest.name)")
        } else {
            Text(count).style(.small)
        }
    }

    private func countryName(_ code: String) -> String {
        Locale(identifier: "en_US").localizedString(forRegionCode: code.uppercased()) ?? code.uppercased()
    }
}

// One card: a tinted icon tile, a title, a muted line and anything extra under it.
private struct ResultRow<Extra: View>: View {
    var icon: String
    var tint: Color
    var tile: Color
    var title: String
    var detail: String?
    @ViewBuilder var extra: () -> Extra

    init(icon: String, tint: Color, tile: Color, title: String, detail: String?, @ViewBuilder extra: @escaping () -> Extra = { EmptyView() }) {
        self.icon = icon; self.tint = tint; self.tile = tile; self.title = title; self.detail = detail; self.extra = extra
    }

    var body: some View {
        WhiteCard {
            HStack(alignment: .top, spacing: 12) {
                IconCircle(systemName: icon, tint: tint, background: tile)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).style(.label).fixedSize(horizontal: false, vertical: true)
                    if let detail { Text(detail).style(.small).fixedSize(horizontal: false, vertical: true) }
                    extra()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
