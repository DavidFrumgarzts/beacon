import SwiftUI

// Runs the picture intro and then the setup steps in order, then marks setup done. Each step has a back arrow to the one before.
struct OnboardingFlow: View {
    @EnvironmentObject private var store: LocalStore
    @State private var step: OnboardingStep = .intro
    @State private var introStart = 0 // back from contacts opens the intro on its last screen

    var body: some View {
        Group {
            switch step {
            case .intro: IntroScreen(startPage: introStart, onDone: next, onSkip: next)
            case .contacts: ContactsStep(onNext: next, onBack: back)
            case .trip: BookingScreen(mode: .onboarding, onBack: back, onNext: next)
            case .getReady: GetReadyStep(onDone: { store.onboardingDone = true }, onBack: back)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: step)
    }

    private func next() { if let next = OnboardingSteps.next(step) { step = next } }
    private func back() {
        guard let previous = OnboardingSteps.previous(step) else { return }
        if previous == .intro { introStart = IntroPages.last }
        step = previous
    }
}
