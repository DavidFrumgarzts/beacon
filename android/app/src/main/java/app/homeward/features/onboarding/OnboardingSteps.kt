package app.homeward.features.onboarding

// PURE LOGIC: the order of onboarding steps and when "Continue" is allowed. Tested in OnboardingStepsTest.
// The picture intro comes first (four screens she swipes through, IntroPages.kt), before anything is asked.
enum class OnboardingStep { Intro, Contacts, Permissions, GetReady }

object OnboardingSteps {
    val all = OnboardingStep.entries

    fun next(step: OnboardingStep): OnboardingStep? = all.getOrNull(step.ordinal + 1)
    fun previous(step: OnboardingStep): OnboardingStep? = all.getOrNull(step.ordinal - 1)

    // "Skip" on the intro goes to the first step that asks for something.
    val afterSkip = OnboardingStep.Contacts

    // Contacts needs at least one person: an SOS that goes to nobody is worse than no app.
    fun canContinue(step: OnboardingStep, contactCount: Int): Boolean =
        step != OnboardingStep.Contacts || contactCount > 0

    // The progress bar counts only the setup steps (the intro has no bar).
    const val SETUP_STEPS = 3
    fun progressIndex(step: OnboardingStep): Int = step.ordinal - 1
}
