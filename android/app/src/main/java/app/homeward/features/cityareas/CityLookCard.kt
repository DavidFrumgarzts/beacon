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
import app.homeward.design.components.pictureBox

// The card just above Home's bottom bar while the map shows another city: "Lisbon: 4 areas to avoid at night",
// with "Back to you" to return to the normal Home. Same look as the other cards on Home. No AI.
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
