import SwiftUI

// The first thing a new user sees: one night in Lapa, on one screen, in the same words as the web app.
// The map shows the dangerous area and Beacon's way around it. Then setup starts.
// The story is based on news reports and the person is not named.
struct StoryStep: View {
    var onNext: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Lapa, Rio de Janeiro · 1:40 a.m.").style(.small)
                Spacer()
                Button("Skip", action: onNext).beaconFont(.label).foregroundStyle(BeaconColors.textMuted).frame(minWidth: 44, minHeight: 44)
            }
            .padding(.horizontal, BeaconSpacing.screen).padding(.bottom, 10)

            StoryMap(withBeacon: true).frame(maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 20) {
                Text("An American tourist was walking back from a bar in Rio at night. His map took the quickest way, into a dangerous area, and never warned him. Beacon shows you the areas to avoid and walks you around them.")
                    .style(.heading).fixedSize(horizontal: false, vertical: true)
                PrimaryButton(label: "Start with Beacon", action: onNext)
            }
            .padding(.horizontal, BeaconSpacing.screen).padding(.top, 28).padding(.bottom, 16)
            // The text sits on a warm panel with round top corners, overlapping the map.
            .background(BeaconColors.background.clipShape(UnevenRoundedRectangle(topLeadingRadius: BeaconRadius.sheet, topTrailingRadius: BeaconRadius.sheet, style: .continuous)).ignoresSafeArea(edges: .bottom))
            .padding(.top, -BeaconRadius.sheet)
        }
        .background(BeaconColors.background.ignoresSafeArea())
    }
}
