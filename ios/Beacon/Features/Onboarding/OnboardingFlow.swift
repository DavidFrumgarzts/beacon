import SwiftUI

// Runs the picture intro and then the setup steps in order, then marks setup done. Every screen is a picture
// screen in one look (web/live/js/onboard.js): a soft tint, a picture, a bold headline, one thing asked at a time.
struct OnboardingFlow: View {
    @EnvironmentObject private var store: LocalStore
    @State private var step: OnboardingStep = .intro

    var body: some View {
        Group {
            switch step {
            case .intro: IntroScreen(onDone: next, onSkip: next)
            case .contacts: PeopleStep(onNext: next)
            case .trip: StayStep(onNext: next)
            case .getReady: GetReadyStep(onDone: { store.onboardingDone = true })
            }
        }
        .animation(.easeInOut(duration: 0.2), value: step)
    }

    private func next() { if let next = OnboardingSteps.next(step) { step = next } }
}
