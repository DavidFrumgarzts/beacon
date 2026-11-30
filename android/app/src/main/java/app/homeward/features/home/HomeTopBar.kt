package app.homeward.features.home

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.homeward.R
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.pictureBox
import app.homeward.design.components.picturePress
import app.homeward.features.safetypack.ZoneLevel

// The one bar at the top of Home: the lighthouse, "Ask Beacon anything" and a blue arrow. A tap opens Ask Beacon.
@Composable
fun HomeAskBar(onAsk: () -> Unit, modifier: Modifier = Modifier) {
    Row(
        modifier.fillMaxWidth().picturePress(RoundedCornerShape(22.dp), onClickLabel = "Ask Beacon", onClick = onAsk)
            .padding(start = 12.dp, end = 6.dp, top = 6.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        BeaconMark(28)
        Text("Ask Beacon anything", style = HomewardType.Body, color = HomewardColors.TextMuted, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        Box(Modifier.size(44.dp).background(HomewardColors.Primary, RoundedCornerShape(15.dp)).border(2.dp, HomewardColors.Text, RoundedCornerShape(15.dp)), contentAlignment = Alignment.Center) {
            Icon(Icons.AutoMirrored.Outlined.ArrowForward, null, tint = Color.White)
        }
    }
}

// A quiet line under the Ask bar, only while Beacon doesn't know where she is.
@Composable
fun HomeHint(text: String, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(50)
    Text(text, style = HomewardType.Small, color = HomewardColors.Text,
        modifier = modifier.pictureBox(shape).padding(horizontal = 12.dp, vertical = 8.dp))
}

// Beacon's mark, the lighthouse: on the Ask bar here and at the top of the chat (Ask Beacon).
@Composable
fun BeaconMark(size: Int, modifier: Modifier = Modifier) {
    Image(painterResource(R.mipmap.ic_launcher), null, modifier.size(size.dp).clip(RoundedCornerShape((size * 0.29f).dp)))
}

// "Avoid at night · Careful": the small white map key under the Ask bar (HomeText.legend says what is in it).
@Composable
fun MapLegend(levels: List<ZoneLevel>, modifier: Modifier = Modifier) {
    Row(
        modifier.pictureBox(RoundedCornerShape(14.dp)).padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        levels.forEach { level ->
            val color = if (level == ZoneLevel.Avoid) HomewardColors.Red else HomewardColors.Yellow
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Box(Modifier.size(14.dp).background(color.copy(alpha = 0.18f), RoundedCornerShape(4.dp)).border(2.dp, color, RoundedCornerShape(4.dp)))
                Text(if (level == ZoneLevel.Avoid) "Avoid at night" else "Careful", style = HomewardType.Small, color = HomewardColors.Text, maxLines = 1)
            }
        }
    }
}
