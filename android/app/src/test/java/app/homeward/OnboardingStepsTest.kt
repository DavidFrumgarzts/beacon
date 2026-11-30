package app.homeward

import app.homeward.features.onboarding.OnboardingStep
import app.homeward.features.onboarding.OnboardingSteps
import org.junit.Assert.*
import org.junit.Test

// Checks onboarding order and that you can't skip adding a contact.
class OnboardingStepsTest {
    @Test fun order() {
        assertEquals(listOf(OnboardingStep.Intro, OnboardingStep.Contacts, OnboardingStep.Permissions, OnboardingStep.GetReady), OnboardingSteps.all)
        assertEquals(OnboardingStep.Contacts, OnboardingSteps.next(OnboardingStep.Intro))
        assertEquals(OnboardingStep.Permissions, OnboardingSteps.next(OnboardingStep.Contacts))
        assertNull(OnboardingSteps.next(OnboardingStep.GetReady))
        assertNull(OnboardingSteps.previous(OnboardingStep.Intro))
    }

    @Test fun skipGoesToTheFirstStepThatAsksForSomething() = assertEquals(OnboardingStep.Contacts, OnboardingSteps.afterSkip)

    @Test fun progressBarSkipsTheIntro() {
        assertEquals(0, OnboardingSteps.progressIndex(OnboardingStep.Contacts))
        assertEquals(OnboardingSteps.SETUP_STEPS - 1, OnboardingSteps.progressIndex(OnboardingStep.GetReady))
    }

    @Test fun contactsNeedsAtLeastOne() {
        assertFalse(OnboardingSteps.canContinue(OnboardingStep.Contacts, 0))
        assertTrue(OnboardingSteps.canContinue(OnboardingStep.Contacts, 1))
        assertTrue(OnboardingSteps.canContinue(OnboardingStep.Intro, 0))
    }
}
