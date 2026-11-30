package app.homeward.features.cityareas

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.WithDetails
import app.homeward.design.components.pictureBox

// The card just above Home's bottom bar while the map shows another city: "Lisbon: 4 areas to avoid at night",
// with "Back to you" to return to the normal Home. Same look as the other cards on Home. No AI.
// Its line is always in view: it says how to see why, or that no areas doesn't mean safe. (Opening and closing it
// would also change this card's height, and the map fits itself again each time that happens.)
@Composable
fun CityLookCard(look: CityLook, onBack: () -> Unit, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(22.dp)
    Row(
        modifier.fillMaxWidth().pictureBox(shape).padding(start = 16.dp, top = 12.dp, bottom = 12.dp, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text(CityAreas.cardTitle(look), style = HomewardType.Label)
            Text(CityAreas.cardNote(look), style = HomewardType.Small)
        }
        Text("Back to you", style = HomewardType.Label, color = HomewardColors.Primary, modifier = Modifier.clickable(onClick = onBack).padding(horizontal = 8.dp, vertical = 12.dp))
    }
}

// What a tap on a red area shows: its name and why, always. The sites it comes from open when she taps "Reported
// online". With no "why", everything is in view.
@Composable
fun CityAreaDetails(area: CityArea) {
    if (area.why.isBlank() || area.sources.isEmpty()) Text(CityAreas.about(area), style = HomewardType.Body)
    else Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("${area.name}\n\n${area.why}", style = HomewardType.Body)
        WithDetails("the sources", area.sources.joinToString(" · "), tapRow = true) { Text(CityAreas.REPORTED, style = HomewardType.Body) }
    }
}
