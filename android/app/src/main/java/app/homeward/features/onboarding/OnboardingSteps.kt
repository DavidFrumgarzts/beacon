package app.homeward.features.onboarding

// PURE LOGIC: the order of onboarding steps and when "Continue" is allowed. Tested in OnboardingStepsTest.
// The picture intro comes first (four screens she swipes through, IntroPages.kt), before anything is asked.
// Every step after it is a picture screen too (PictureStep.kt). Contacts asks one question per screen (PeopleAsk.kt).
enum class OnboardingStep { Intro, Contacts, Permissions, Stay, GetReady }

object OnboardingSteps {
    val all = OnboardingStep.entries

    fun next(step: OnboardingStep): OnboardingStep? = all.getOrNull(step.ordinal + 1)
    fun previous(step: OnboardingStep): OnboardingStep? = all.getOrNull(step.ordinal - 1)

    // "Skip" on the intro goes to the first step that asks for something.
    val afterSkip = OnboardingStep.Contacts

    // Contacts needs at least one person: an SOS that goes to nobody is worse than no app.
    fun canContinue(step: OnboardingStep, contactCount: Int): Boolean =
        step != OnboardingStep.Contacts || contactCount > 0

    // "Where are you staying?": the only step she may skip without doing anything.
    const val STAY_TITLE = "Where are\nyou staying?"
    // The headline stands alone, as on the website: the field and its button say the rest.
    const val STAY_DESCRIPTION = "The traveler arrives with a suitcase at a small hotel next to a house, under a map pin with a home on it."
    const val STAY_PLACEHOLDER = "Street and number, city, country"
    const val STAY_SAVE = "Save this address"
    const val STAY_CONTINUE = "Continue" // the button once the address is saved

    // The button saves a typed address; once that address is saved it goes on.
    fun stayButton(typed: String, saved: String?): String = if (saved != null && typed.trim() == saved) STAY_CONTINUE else STAY_SAVE
}
