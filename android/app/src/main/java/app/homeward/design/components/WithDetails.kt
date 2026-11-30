package app.homeward.design.components

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType

// The app's one way to show a description, the same as the iPhone's: the basics always, the description in place
// when she asks for it.
// - `tapRow = true`: tapping the row does nothing else, so the whole row opens it. Nothing inside `row` may be pressed.
// - `tapRow = false`: the row already does something (its own button), so only the info button beside it opens it.
// Never put in `details`: warnings about red areas, errors, SOS or alert status, emergency numbers, what people with
// her link can see, what a permission is for, or anything else she needs in an emergency.
@Composable
fun WithDetails(
    about: String, // for TalkBack: "Scan" is read as "About Scan"
    details: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    tapRow: Boolean = false,
    row: @Composable () -> Unit,
) {
    var open by rememberSaveable { mutableStateOf(false) }
    val press = Modifier
        .clickable(role = Role.Button, onClickLabel = if (open) "Hide the description" else "Show the description") { open = !open }
        .semantics { stateDescription = if (open) "Expanded" else "Collapsed" }

    Column(modifier.fillMaxWidth()) {
        Row(
            if (tapRow) Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).then(press) else Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Box(Modifier.weight(1f)) { row() }
            Box(Modifier.size(48.dp).then(if (tapRow) Modifier else Modifier.clip(RoundedCornerShape(50)).then(press)), contentAlignment = Alignment.Center) {
                Icon(if (open) Icons.Filled.Info else Icons.Outlined.Info, "About $about", tint = HomewardColors.TextMuted, modifier = Modifier.size(20.dp))
            }
        }
        // The fade follows Android's "Remove animations" setting by itself.
        AnimatedVisibility(open, enter = fadeIn(tween(150)), exit = fadeOut(tween(150))) {
            Box(Modifier.fillMaxWidth().padding(top = 8.dp)) { details() }
        }
    }
}

// For a plain text description.
@Composable
fun WithDetails(about: String, text: String, modifier: Modifier = Modifier, tapRow: Boolean = false, row: @Composable () -> Unit) =
    WithDetails(about, { Text(text, style = HomewardType.Small) }, modifier, tapRow, row)
