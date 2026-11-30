package app.homeward.features.onboarding

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import app.homeward.R
import app.homeward.app.AppServices
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.LinkButton
import app.homeward.design.components.PictureField
import app.homeward.design.components.PrimaryButton
import app.homeward.design.components.WithDetails
import app.homeward.design.components.pictureBox
import app.homeward.features.stay.StayFinder
import app.homeward.features.stay.StayPlace
import app.homeward.features.stay.StayPlaces
import app.homeward.features.stay.StaySuggest
import app.homeward.features.stay.StayResult
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// "Where are you staying?" (Figma "05 Where are you staying"; the website's web/live/js/onboard.js, stay()).
// One blue picture screen like the intro's first: the picture, the headline, then her address and
// "Save this address", and "Skip" at the bottom left. Skip always goes on.
// Home opens the same screen to add or change the address (`fromHome`, with "Cancel"): saving goes straight back, and
// the old address stays until a new one is saved.
// NO AI. The address is found on OpenStreetMap (needs a connection once) and saved on the phone (stay/).
// The website can also find her hotel in her email; this app has no email reader, so that choice is not here.
@Composable
fun StayStep(onNext: () -> Unit, fromHome: Boolean = false) {
    val scope = rememberCoroutineScope()
    val keyboard = LocalSoftwareKeyboardController.current
    var saved by remember { mutableStateOf(AppServices.stay.load()?.name) } // the address already saved, if any
    var address by remember { mutableStateOf(saved.orEmpty()) }
    var finding by remember { mutableStateOf(false) }
    var result by remember { mutableStateOf<StayResult?>(null) }
    val button = OnboardingSteps.stayButton(address, saved)

    // Addresses suggested once she stops typing. A new letter cancels the question before it.
    var suggestions by remember { mutableStateOf(emptyList<StayPlace>()) }
    LaunchedEffect(address, saved, finding) {
        suggestions = emptyList()
        val typed = StayPlaces.typed(address)
        if (finding || typed == saved || typed.length < StaySuggest.MIN_LETTERS) return@LaunchedEffect
        delay(StaySuggest.PAUSE_MILLIS)
        suggestions = StayFinder.suggest(typed, AppServices.location.lastKnown())
    }
    fun choose(place: StayPlace) {
        keyboard?.hide()
        result = StayFinder.keep(place)
        if (result == StayResult.Saved) { saved = place.name; address = place.name; if (fromHome) onNext() }
    }

    val submit = {
        if (button == OnboardingSteps.STAY_CONTINUE) onNext()
        else if (!finding && address.isNotBlank()) {
            keyboard?.hide()
            finding = true
            result = null
            scope.launch {
                val typed = StayPlaces.typed(address)
                result = StayFinder.save(typed)
                if (result == StayResult.Saved) { saved = typed; address = typed; if (fromHome) onNext() }
                finding = false
            }
        }
    }

    Column(Modifier.fillMaxSize().background(HomewardColors.PrimaryTint).systemBarsPadding().imePadding().padding(bottom = 28.dp)) {
        // The picture takes what is left above the words (less when the keyboard is up).
        if (suggestions.isEmpty()) IntroPicture(OnboardingSteps.STAY_DESCRIPTION, HomewardColors.PrimaryShape, mirrored = false, Modifier.weight(1f).heightIn(max = 360.dp)) {
            Image(painterResource(R.drawable.intro_5_stay), contentDescription = null, modifier = Modifier.fillMaxWidth().aspectRatio(INTRO_PICTURE_RATIO))
        } else Spacer(Modifier.weight(1f)) // room for the suggestions over the keyboard
        Column(Modifier.padding(horizontal = 28.dp)) {
            IntroWords(OnboardingSteps.STAY_TITLE)
            Spacer(Modifier.height(20.dp))
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                PictureField(
                    address, { address = it.take(StayPlaces.MAX_LENGTH); result = null }, OnboardingSteps.STAY_PLACEHOLDER, says = "Your address", enabled = !finding,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { submit() }),
                )
                if (suggestions.isNotEmpty()) Column(Modifier.fillMaxWidth().pictureBox(RoundedCornerShape(16.dp))) {
                    suggestions.forEach { place ->
                        Text(place.name, style = HomewardType.Small, color = HomewardColors.Text, maxLines = 1, overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = "Save this address") { choose(place) }.padding(horizontal = 16.dp, vertical = 13.dp))
                    }
                }
                // What happened to the address, in one line; read out by TalkBack when it appears.
                val line = if (finding) StayPlaces.FINDING else result?.message.orEmpty()
                Box(Modifier.semantics { liveRegion = LiveRegionMode.Polite }) {
                    val about = result?.about.takeIf { !finding }
                    if (about != null) WithDetails("the saved address", about, Modifier.padding(horizontal = 2.dp), tapRow = true) { Text(line, style = HomewardType.Small, color = HomewardColors.Text) }
                    else if (line.isNotEmpty()) Text(line, style = HomewardType.Small, color = HomewardColors.Text, modifier = Modifier.padding(horizontal = 2.dp))
                }
                PrimaryButton(button, enabled = !finding && address.isNotBlank(), onClick = submit)
                LinkButton(if (fromHome) "Cancel" else "Skip", onClick = onNext)
            }
        }
    }
}
