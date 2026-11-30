package app.homeward.features.onboarding

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

// The frame of every setup screen after the intro, the same as the website's (web/live/js/onboard.js): a soft
// tint, the flat shapes, a picture on top, then the headline and the one thing the screen asks.
// A screen with a text field (`scrolls = false`) gives the picture whatever is left above the words, so the
// field stays in view over the keyboard. A screen with a list (`scrolls = true`) scrolls as a whole.
@Composable
internal fun PictureStep(
    tint: Color, shape: Color, description: String, scrolls: Boolean = false, mirrored: Boolean = false,
    picture: @Composable BoxScope.() -> Unit,
    content: @Composable ColumnScope.() -> Unit,
) {
    BoxWithConstraints(Modifier.fillMaxSize().background(tint).systemBarsPadding().imePadding()) {
        val frame = if (scrolls) Modifier.fillMaxSize().verticalScroll(rememberScrollState()) else Modifier.fillMaxSize()
        val fixed = minOf(300.dp, maxHeight * 0.34f) // scrolling: the picture has a fixed height, a third of the screen at most
        Column(frame.padding(bottom = 28.dp)) {
            IntroPicture(description, shape, mirrored, if (scrolls) Modifier.height(fixed) else Modifier.weight(1f).heightIn(max = 300.dp), picture)
            Column(Modifier.padding(horizontal = 28.dp), content = content)
        }
    }
}
