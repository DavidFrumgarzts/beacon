package app.homeward.features.onboarding

import androidx.activity.compose.BackHandler
import androidx.compose.runtime.*
import app.homeward.app.AppServices

// Runs the onboarding steps in order (back button goes one step back), then marks it done.
@Composable
fun OnboardingFlow(onFinished: () -> Unit) {
    var step by remember { mutableStateOf(OnboardingStep.Intro) }
    var introPage by remember { mutableIntStateOf(0) } // where she left the intro, so back returns to that screen
    val next = { OnboardingSteps.next(step)?.let { step = it } }
    OnboardingSteps.previous(step)?.let { prev -> BackHandler { step = prev } }

    when (step) {
        OnboardingStep.Intro -> IntroStep(
            startPage = introPage,
            onDone = { introPage = IntroPages.all.lastIndex; next() },
            onSkip = { introPage = 0; step = OnboardingSteps.afterSkip },
        )
        OnboardingStep.Contacts -> ContactsStep(onNext = { next() })
        OnboardingStep.Permissions -> PermissionsStep(onNext = { next() })
        OnboardingStep.Stay -> StayStep(onNext = { next() })
        OnboardingStep.GetReady -> GetReadyStep(onDone = { AppServices.onboarding.markDone(); onFinished() })
    }
}
