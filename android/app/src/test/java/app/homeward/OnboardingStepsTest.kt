package app.homeward

import app.homeward.features.onboarding.OnboardingStep
import app.homeward.features.onboarding.OnboardingSteps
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

    @Test fun progressBarSkipsThePictureScreens() {
        assertEquals(3, OnboardingSteps.SETUP_STEPS)
        assertEquals(0, OnboardingSteps.progressIndex(OnboardingStep.Contacts))
        assertEquals(1, OnboardingSteps.progressIndex(OnboardingStep.Permissions))
        assertEquals(OnboardingSteps.SETUP_STEPS - 1, OnboardingSteps.progressIndex(OnboardingStep.GetReady))
    }

    @Test fun whereAreYouStayingCanAlwaysBeSkipped() = assertTrue(OnboardingSteps.canContinue(OnboardingStep.Stay, 0))

    // The Android app has no way back and no hospital check yet, so the screen must not promise them.
    @Test fun whereAreYouStayingSaysOnlyWhatTheAppDoes() {
        assertEquals("Where are\nyou staying?", OnboardingSteps.STAY_TITLE)
        assertEquals("Your home or your hotel. Beacon saves it on your phone and shows it on your map.", OnboardingSteps.STAY_TEXT)
        for (word in listOf("hospital", "email", "way back")) assertFalse(word, OnboardingSteps.STAY_TEXT.contains(word, ignoreCase = true))
        assertEquals("Street and number, city, country", OnboardingSteps.STAY_PLACEHOLDER)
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
