package app.homeward

import app.homeward.features.onboarding.OnboardingStep
import app.homeward.features.onboarding.OnboardingSteps
import app.homeward.features.stay.StayResult
import org.junit.Assert.*
import org.junit.Test

// Checks onboarding order, that you can't skip adding a contact, and the words of "Where are you staying?".
class OnboardingStepsTest {
    @Test fun order() {
        assertEquals(listOf(OnboardingStep.Intro, OnboardingStep.Contacts, OnboardingStep.Permissions, OnboardingStep.Stay, OnboardingStep.GetReady), OnboardingSteps.all)
        assertEquals(OnboardingStep.Contacts, OnboardingSteps.next(OnboardingStep.Intro))
        assertEquals(OnboardingStep.Permissions, OnboardingSteps.next(OnboardingStep.Contacts))
        assertEquals(OnboardingStep.Stay, OnboardingSteps.next(OnboardingStep.Permissions))
        assertEquals(OnboardingStep.GetReady, OnboardingSteps.next(OnboardingStep.Stay))
        assertEquals(OnboardingStep.Stay, OnboardingSteps.previous(OnboardingStep.GetReady))
        assertNull(OnboardingSteps.next(OnboardingStep.GetReady))
        assertNull(OnboardingSteps.previous(OnboardingStep.Intro))
    }

    @Test fun skipGoesToTheFirstStepThatAsksForSomething() = assertEquals(OnboardingStep.Contacts, OnboardingSteps.afterSkip)

    @Test fun whereAreYouStayingCanAlwaysBeSkipped() = assertTrue(OnboardingSteps.canContinue(OnboardingStep.Stay, 0))

    // The headline stands alone (no paragraph under it, as on the website). What the app does with the address is
    // said once it is saved, and it must not promise the way back or a hospital check: the Android app has neither yet.
    @Test fun whereAreYouStayingSaysOnlyWhatTheAppDoes() {
        assertEquals("Where are\nyou staying?", OnboardingSteps.STAY_TITLE)
        assertEquals("Street and number, city, country", OnboardingSteps.STAY_PLACEHOLDER)
        assertEquals("Saved.", StayResult.Saved.message)
        assertEquals("Beacon will use it as the place you are staying.", StayResult.Saved.about)
        for (word in listOf("hospital", "email", "way back")) StayResult.entries.forEach { assertFalse(word, it.message.contains(word, ignoreCase = true)) }
    }

    @Test fun theStayButtonSavesThenGoesOn() {
        assertEquals("Save this address", OnboardingSteps.stayButton("Rua da Lapa 10, Rio", null))
        assertEquals("Continue", OnboardingSteps.stayButton(" Rua da Lapa 10, Rio ", "Rua da Lapa 10, Rio"))
        assertEquals("Save this address", OnboardingSteps.stayButton("Rua da Lapa 12, Rio", "Rua da Lapa 10, Rio")) // she changed it
    }

    @Test fun contactsNeedsAtLeastOne() {
        assertFalse(OnboardingSteps.canContinue(OnboardingStep.Contacts, 0))
        assertTrue(OnboardingSteps.canContinue(OnboardingStep.Contacts, 1))
        assertTrue(OnboardingSteps.canContinue(OnboardingStep.Intro, 0))
    }
}
