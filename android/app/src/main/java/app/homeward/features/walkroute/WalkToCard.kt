package app.homeward.features.walkroute

import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.NearMe
import androidx.compose.material.icons.outlined.WarningAmber
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.PrimaryButton
import app.homeward.design.components.pictureBox
import app.homeward.design.components.picturePress

// The short card just above Home's bottom bar while the map shows a walk: what she must know first
// (WalkTo.warnings), the place, how far and how long, "Navigate" and close. The same card as the iPhone's. No AI.
// planning = another route is being worked out and will take this one's place. This one's warnings stay until then.
@Composable
fun WalkToCard(way: WalkWay, warnings: List<String>, planning: Boolean, onNavigate: () -> Unit, onClose: () -> Unit, modifier: Modifier = Modifier) {
    Column(
        // Scrolls when the text is set very large, so it can never push the bar with SOS off the screen.
        modifier.fillMaxWidth().heightIn(max = (LocalConfiguration.current.screenHeightDp * 0.58f).dp)
            .pictureBox(RoundedCornerShape(22.dp)).verticalScroll(rememberScrollState()).padding(start = 16.dp, top = 12.dp, bottom = 13.dp, end = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                WalkWarnings(warnings)
                if (way.route.dangerMetres > 0) Text(WalkTo.DANGER_ADVICE, style = HomewardType.Small, color = HomewardColors.Text)
                Column {
                    Text(way.to.name, style = HomewardType.Heading, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Text(WalkTo.text(way), style = HomewardType.Body)
                }
            }
            Icon(Icons.Outlined.Close, "End walk", tint = HomewardColors.TextMuted,
                modifier = Modifier.offset(x = 10.dp).clip(RoundedCornerShape(50)).clickable(role = Role.Button, onClick = onClose).padding(12.dp).size(20.dp))
        }
        PrimaryButton(if (planning) "Finding the new way…" else "Navigate", enabled = !planning, onClick = onNavigate)
    }
}

// Over the map in the walking view: the warnings (always, until she ends the walk) and what is wrong right now, or
// "You've arrived." With nothing to say it isn't there at all. How far is left and End are in Home's bar (HomeBar).
// It scrolls before it could ever reach the SOS button.
@Composable
fun GuideStrip(warnings: List<String>, message: String?, modifier: Modifier = Modifier) {
    if (warnings.isEmpty() && message == null) return
    Column(
        modifier.fillMaxWidth().heightIn(max = (LocalConfiguration.current.screenHeightDp * 0.4f).dp)
            .pictureBox(RoundedCornerShape(22.dp)).verticalScroll(rememberScrollState()).padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        WalkWarnings(warnings)
        if (message != null) Text(message, style = HomewardType.Label, modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
    }
}

@Composable
private fun WalkWarnings(warnings: List<String>) { // one line each, never cut short
    warnings.forEach { text ->
        Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(Icons.Outlined.WarningAmber, "Warning", tint = HomewardColors.Amber, modifier = Modifier.size(18.dp))
            Text(text, style = HomewardType.Label)
        }
    }
}

// Shown once she has moved the map herself: puts it back on her.
@Composable
fun RecenterButton(onClick: () -> Unit, modifier: Modifier = Modifier) {
    Box(
        modifier.picturePress(RoundedCornerShape(18.dp), onClick = onClick).heightIn(min = 48.dp).padding(horizontal = 18.dp),
        contentAlignment = Alignment.Center,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(Icons.Outlined.NearMe, null, tint = HomewardColors.Primary, modifier = Modifier.size(18.dp))
            Text("Recenter", style = HomewardType.Label)
        }
    }
}
