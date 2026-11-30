import SwiftUI

// "Check your hotel" (Figma page "iPhone · Booking & trip", frames Booking 02 to 06). Paste a booking
// confirmation or try the sample; Beacon reads it (on this iPhone only for a real booking), finds the hotel on
// the map, the hospitals around it and the drive to the nearest one, checks it against the areas to avoid, and
// shows the police and ambulance numbers. Opened from Home, and as the trip step near the end of setup (with Skip).
struct BookingScreen: View {
    enum Mode { case home, onboarding }
    var mode: Mode = .home
    var onBack: () -> Void
    var onNext: () -> Void = {}       // setup only: Skip, or Next after a check
    var first: BookingCheck? = nil    // setup only: opens on this result (the address she just typed on "Where are you staying?")

    @EnvironmentObject private var packs: PackStore
    @EnvironmentObject private var location: LocationService
    @EnvironmentObject private var city: CityService
    @State private var text = ""
    @State private var busy = false
    @State private var stage = 0
    @State private var hotel: String?
    @State private var note: String?
    @State private var result: BookingCheck?
    @State private var checked = 0     // haptic trigger
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar.frame(minHeight: 44)
            ScrollView {
                VStack(alignment: .leading, spacing: result == nil ? BeaconSpacing.section : 12) {
                    if busy { checking }
                    else if let result { BookingResultView(result: result, pack: packs.pack, researched: city.researched, city: city.city.name,
                                                              phoneCountry: city.help(packs.pack, at: location.lastFix?.point).countryCode) }
                    else { entry }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 12).padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            buttons
        }
        .padding(.horizontal, BeaconSpacing.screen).padding(.top, 12).padding(.bottom, 16)
        .background(BeaconColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.success, trigger: checked)
        .onAppear { if result == nil { result = first ?? (mode == .home ? BookingStore.saved : nil) } }
    }

    @ViewBuilder private var topBar: some View {
        HStack(spacing: 12) {
            BackButton(action: onBack)
            if mode == .onboarding {
                ProgressDots(current: OnboardingSteps.progressIndex(.trip), total: OnboardingSteps.setupSteps)
                Button("Skip", action: onNext).style(.label, color: BeaconColors.textMuted).frame(minHeight: BeaconSize.minTap)
            } else {
                Text("Check your hotel").style(.small)
                Spacer()
            }
        }
    }

    // Paste or sample (Booking 02 / 06).
    @ViewBuilder private var entry: some View {
        Text(mode == .onboarding ? "Traveling somewhere new?" : "Is there a hospital near your hotel?").style(.title).fixedSize(horizontal: false, vertical: true)
        if mode == .onboarding {
            Text("Beacon reads your hotel booking and saves the nearest hospital, the drive there and the local police and ambulance numbers.")
                .style(.body).fixedSize(horizontal: false, vertical: true)
        }
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Paste your booking confirmation").style(.body, color: BeaconColors.textMuted).padding(.horizontal, 16).padding(.vertical, 14).allowsHitTesting(false)
                }
                TextEditor(text: $text).beaconFont(.body).foregroundStyle(BeaconColors.text)
                    .scrollContentBackground(.hidden).padding(.horizontal, 11).padding(.vertical, 6)
                    .focused($typing)
                    .accessibilityLabel("Your booking confirmation")
            }
            .frame(height: 150)
            .background(BeaconColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.field, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: BeaconRadius.field, style: .continuous).stroke(BeaconColors.border, lineWidth: 1))
            Text("Read on this iPhone. Your booking is never sent to a cloud AI.").style(.small).fixedSize(horizontal: false, vertical: true)
            if let note { Text(note).style(.label, color: BeaconColors.text).fixedSize(horizontal: false, vertical: true) }
        }
    }

    // Checking your booking (Booking 03).
    @ViewBuilder private var checking: some View {
        Text("Checking your booking").style(.title)
        WhiteCard {
            VStack(alignment: .leading, spacing: 16) {
                let stages = ["Reading your booking", hotel.map { "Finding \($0) on the map" } ?? "Finding your hotel on the map",
                              "Looking for hospitals around it", "Checking the drive to the nearest one"]
                ForEach(stages.indices, id: \.self) { i in
                    HStack(spacing: 12) {
                        ZStack {
                            Circle().fill(i < stage ? BeaconColors.greenTint : i == stage ? BeaconColors.primaryTint : BeaconColors.surfaceAlt)
                            if i < stage { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(BeaconColors.green) }
                            else if i == stage { Circle().fill(BeaconColors.primary).frame(width: 8, height: 8) }
                        }
                        .frame(width: 24, height: 24)
                        Text(stages[i]).style(.label, color: i > stage ? BeaconColors.textMuted : BeaconColors.text).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(i < stage ? "Done" : i == stage ? "Now" : "")
                }
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        VStack(spacing: 10) {
            if busy {
                EmptyView()
            } else if result != nil {
                PrimaryButton(label: mode == .onboarding ? "Next" : "Done", action: mode == .onboarding ? onNext : onBack)
                Button { result = nil; note = nil; text = "" } label: {
                    Text("Check another booking").style(.label, color: BeaconColors.primary).frame(maxWidth: .infinity, minHeight: BeaconSize.minTap)
                }
                .buttonStyle(.plain)
            } else {
                PrimaryButton(label: "Check this booking", enabled: !text.isBlank) { run(text) }
                SecondaryButton(label: "Try a sample booking") { run(Booking.sample) }
            }
        }
    }

    private func run(_ input: String) {
        let input = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, !busy else { return }
        typing = false
        busy = true; stage = 0; hotel = nil; note = nil
        Task {
            let outcome = await BookingFlow.check(input) { s, name in
                stage = s
                if let name { hotel = name }
            }
            busy = false
            switch outcome {
            case .success(let r): result = r; checked += 1
            case .failure(let error): note = error.text
            }
        }
    }
}

// The white button with blue words, for the second choice on a screen.
struct SecondaryButton: View {
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label).style(.label, color: BeaconColors.primary)
                .frame(maxWidth: .infinity, minHeight: BeaconSize.button)
                .background(BeaconColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.button, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: BeaconRadius.button, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
