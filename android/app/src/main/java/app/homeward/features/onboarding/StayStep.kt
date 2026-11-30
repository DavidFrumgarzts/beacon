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
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import app.homeward.R
import app.homeward.app.AppServices
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.PrimaryButton
import app.homeward.features.stay.StayFinder
import app.homeward.features.stay.StayPlaces
import app.homeward.features.stay.StayResult
import kotlinx.coroutines.launch

// "Where are you staying?" (Figma "05 Where are you staying"; the website's web/live/js/onboard.js, stay()).
// One blue picture screen like the intro's first: the picture, the headline, one line, then her address and
// "Save this address", and "Skip" at the bottom left. Skip always goes on.
// NO AI. The address is found on OpenStreetMap (needs a connection once) and saved on the phone (stay/).
// The website can also find her hotel in her email; this app has no email reader, so that choice is not here.
@Composable
fun StayStep(onNext: () -> Unit) {
    val scope = rememberCoroutineScope()
    val keyboard = LocalSoftwareKeyboardController.current
    var saved by remember { mutableStateOf(AppServices.stay.load()?.name) } // the address already saved, if any
    var address by remember { mutableStateOf(saved.orEmpty()) }
    var finding by remember { mutableStateOf(false) }
    var result by remember { mutableStateOf<StayResult?>(null) }
    val button = OnboardingSteps.stayButton(address, saved)

    val submit = {
        if (button == OnboardingSteps.STAY_CONTINUE) onNext()
        else if (!finding && address.isNotBlank()) {
            keyboard?.hide()
            finding = true
            result = null
            scope.launch {
                val typed = StayPlaces.typed(address)
                result = StayFinder.save(typed)
                if (result == StayResult.Saved) { saved = typed; address = typed }
                finding = false
            }
        }
    }

    Column(Modifier.fillMaxSize().background(HomewardColors.PrimaryTint).systemBarsPadding().imePadding().padding(bottom = 28.dp)) {
        // The picture takes what is left above the words (less when the keyboard is up).
        IntroPicture(OnboardingSteps.STAY_DESCRIPTION, HomewardColors.PrimaryShape, mirrored = false, Modifier.weight(1f).heightIn(max = 360.dp)) {
            Image(painterResource(R.drawable.intro_5_stay), contentDescription = null, modifier = Modifier.fillMaxWidth().aspectRatio(INTRO_PICTURE_RATIO))
        }
        Column(Modifier.padding(horizontal = 28.dp)) {
            IntroWords(OnboardingSteps.STAY_TITLE, OnboardingSteps.STAY_TEXT, minLines = 1)
            Spacer(Modifier.height(20.dp))
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                BasicTextField(
                    address, { address = it.take(StayPlaces.MAX_LENGTH); result = null }, singleLine = true, enabled = !finding,
                    textStyle = HomewardType.Body, cursorBrush = SolidColor(HomewardColors.Primary),
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { submit() }),
                    modifier = Modifier.fillMaxWidth().semantics { contentDescription = "Your address" },
                    decorationBox = { field ->
                        Box(Modifier.fillMaxWidth().height(56.dp).background(HomewardColors.Surface, RoundedCornerShape(16.dp)).padding(horizontal = 16.dp), contentAlignment = Alignment.CenterStart) {
                            if (address.isEmpty()) Text(OnboardingSteps.STAY_PLACEHOLDER, style = HomewardType.Body, color = HomewardColors.TextMuted, maxLines = 1)
                            field()
                        }
                    },
                )
                // What happened to the address, in one line; read out by TalkBack when it appears.
                val line = if (finding) StayPlaces.FINDING else result?.message.orEmpty()
                Box(Modifier.semantics { liveRegion = LiveRegionMode.Polite }) {
                    if (line.isNotEmpty()) Text(line, style = HomewardType.Small, color = HomewardColors.Text, modifier = Modifier.padding(horizontal = 2.dp))
                }
                PrimaryButton(button, enabled = !finding && address.isNotBlank(), onClick = submit)
                Box(
                    Modifier.heightIn(min = 44.dp).widthIn(min = 44.dp).clip(RoundedCornerShape(12.dp)).clickable(role = Role.Button, onClick = onNext),
                    contentAlignment = Alignment.CenterStart,
                ) { Text("Skip", style = HomewardType.Label) }
            }
        }
    }
}
