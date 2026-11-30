package app.homeward.design.components

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType

// The buttons, in the website's picture look (design/components/PictureLook.kt): a dark outline, a solid step
// underneath, and they sink onto it while pressed.

// Full-width button for the one main action on a screen. Blue by default;
// pass color = HomewardColors.Red only for emergency actions (send SOS, call police).
@Composable
fun PrimaryButton(label: String, modifier: Modifier = Modifier, enabled: Boolean = true, color: Color = HomewardColors.Primary, onClick: () -> Unit) {
    Box(
        modifier.fillMaxWidth().alpha(if (enabled) 1f else 0.45f).picturePress(RoundedCornerShape(18.dp), color, enabled, onClick = onClick)
            .heightIn(min = 56.dp).padding(horizontal = 16.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center,
    ) { Text(label, style = HomewardType.Label, color = Color.White, textAlign = TextAlign.Center) }
}

// The second choice on a screen ("Choose from contacts", "Add another person"): the same button in white.
@Composable
fun QuietButton(label: String, modifier: Modifier = Modifier, enabled: Boolean = true, color: Color = HomewardColors.Surface, onClick: () -> Unit) {
    Box(
        modifier.fillMaxWidth().alpha(if (enabled) 1f else 0.45f).picturePress(RoundedCornerShape(18.dp), color, enabled, onClick = onClick)
            .heightIn(min = 56.dp).padding(horizontal = 16.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center,
    ) { Text(label, style = HomewardType.Label, textAlign = TextAlign.Center) }
}

// A plain text button ("Back", "Skip", "Type it instead"): no box, at least 44 dp to tap.
@Composable
fun LinkButton(label: String, modifier: Modifier = Modifier, color: Color = HomewardColors.Text, onClick: () -> Unit) {
    Box(
        modifier.heightIn(min = 44.dp).widthIn(min = 44.dp).clip(RoundedCornerShape(12.dp)).clickable(role = Role.Button, onClick = onClick).padding(horizontal = 2.dp),
        contentAlignment = Alignment.CenterStart,
    ) { Text(label, style = HomewardType.Label, color = color) }
}

// A pill she can tap (a ready-made question, a quick pick, a choice). The chosen one (`on`) turns blue.
@Composable
fun Chip(label: String, modifier: Modifier = Modifier, on: Boolean = false, role: Role = Role.Button, onClick: () -> Unit) {
    Box(
        modifier.semantics { selected = on }.picturePress(RoundedCornerShape(50), if (on) HomewardColors.Primary else HomewardColors.Surface, role = role, onClick = onClick)
            .heightIn(min = 44.dp).padding(horizontal = 16.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center,
    ) { Text(label, style = HomewardType.Label, color = if (on) Color.White else HomewardColors.Text) }
}
