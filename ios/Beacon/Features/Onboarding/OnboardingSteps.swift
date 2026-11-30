import Foundation

// PURE LOGIC: the order of the setup steps and when "Continue" is allowed.
// The intro comes first: four picture screens of what Beacon does (IntroPages). Its first screen asks for her
// location and its last leads into contacts, so there is no separate permissions step.
// Trip comes near the end, as on the web (live/js/onboard.js): its first screen is "Where are you staying?"
// (Logic/StayPage.swift, with Skip), which can open the booking check ("Traveling somewhere new?").
// Same order as Android's OnboardingSteps.kt. Tested in SmallLogicTests and IntroPagesTests.
enum OnboardingStep: Int, CaseIterable, Sendable {
    case intro, contacts, trip, getReady
}

enum OnboardingSteps {
    static func next(_ step: OnboardingStep) -> OnboardingStep? { OnboardingStep(rawValue: step.rawValue + 1) }
    static func previous(_ step: OnboardingStep) -> OnboardingStep? { OnboardingStep(rawValue: step.rawValue - 1) }

    // Contacts needs at least one person: an SOS that goes to nobody is worse than no app.
    static func canContinue(_ step: OnboardingStep, contactCount: Int) -> Bool { step != .contacts || contactCount > 0 }

    // The progress bars count only the setup steps (the intro has none).
    static let setupSteps = 3
    static func progressIndex(_ step: OnboardingStep) -> Int { step.rawValue - 1 }
}
