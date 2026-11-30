package app.homeward.features.walkroute

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.unit.dp
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType

// The card at the top of Home while the map shows the walk to a place she typed into Ask Beacon:
// "Walk to Navy Pier", how far and how long, and what the two lines mean when they differ.
// "Close" returns to the normal Home. Same look as the other cards on the map. No AI.
@Composable
fun WalkToCard(way: WalkWay, onClose: () -> Unit, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(22.dp)
    Row(
        modifier.fillMaxWidth().shadow(8.dp, shape).background(HomewardColors.Surface, shape).padding(start = 16.dp, top = 12.dp, bottom = 12.dp, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text(WalkTo.cardTitle(way), style = HomewardType.Label)
            Text(WalkTo.text(way), style = HomewardType.Small)
            if (way.showShortest) Text(WalkTo.LINES, style = HomewardType.Small)
        }
        Text("Close", style = HomewardType.Label, color = HomewardColors.Primary, modifier = Modifier.clickable(onClick = onClose).padding(horizontal = 8.dp, vertical = 12.dp))
    }
}
