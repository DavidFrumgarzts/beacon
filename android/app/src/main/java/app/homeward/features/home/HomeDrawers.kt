package app.homeward.features.home

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Phone
import androidx.compose.material.icons.outlined.Place
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.homeward.R
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.pictureBox
import app.homeward.features.safeplace.SafePlacePicker

// The card that opens just above the bottom bar: "Help near you", "More", or (with no title) the card for what
// the map is showing. Warm paper, dark outline; scrolls if the text is set very large.
@Composable
fun HomeDrawerBox(title: String?, onClose: () -> Unit, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier.fillMaxWidth().heightIn(max = (LocalConfiguration.current.screenHeightDp * 0.58f).dp)
            .pictureBox(RoundedCornerShape(26.dp), HomewardColors.Background)
            .verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (title != null) Row(verticalAlignment = Alignment.CenterVertically) {
            Text(title, style = HomewardType.Heading, modifier = Modifier.weight(1f))
            Icon(Icons.Outlined.Close, "Close", tint = HomewardColors.TextMuted,
                modifier = Modifier.offset(x = 6.dp).clip(RoundedCornerShape(50)).clickable(role = Role.Button, onClick = onClose).padding(10.dp).size(20.dp))
        }
        content()
    }
}

// Help near you: the nearest open place to get help (a tap shows it on the map), then "I'm OK" and the police call.
@Composable
fun ColumnScope.HelpDrawer(police: String, place: SafePlacePicker.Pick?, onPlace: () -> Unit, onImOk: () -> Unit, onPolice: () -> Unit) {
    if (place != null) PlaceCard(place, Modifier.pictureBox(RoundedCornerShape(22.dp), step = true).clickable(role = Role.Button, onClickLabel = "Show on the map", onClick = onPlace))
    else Text("No open place to get help is saved near you.", style = HomewardType.Small,
        modifier = Modifier.fillMaxWidth().pictureBox(RoundedCornerShape(22.dp)).padding(14.dp))
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        QuickAction("I'm OK", Icons.Outlined.Check, HomewardColors.Green, Modifier.weight(1f).fillMaxHeight(), onImOk)
        QuickAction("Police $police", Icons.Outlined.Phone, HomewardColors.Red, Modifier.weight(1f).fillMaxHeight(), onPolice)
    }
}

// A place to get help: its picture, "name · distance" and "Police · Open 24 hours".
@Composable
fun PlaceCard(pick: SafePlacePicker.Pick, modifier: Modifier = Modifier, trailing: @Composable RowScope.() -> Unit = {}) {
    Row(modifier.fillMaxWidth().padding(14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.size(40.dp).background(HomewardColors.MapPaper, RoundedCornerShape(12.dp)), contentAlignment = Alignment.Center) {
            when (pick.place.kind.lowercase()) {
                "police" -> Image(painterResource(R.drawable.landmark_police), null, Modifier.size(30.dp))
                "hospital" -> Image(painterResource(R.drawable.landmark_hospital), null, Modifier.size(30.dp))
                else -> Icon(Icons.Outlined.Place, null, tint = HomewardColors.Green)
            }
        }
        Column(Modifier.weight(1f)) {
            Text("${pick.place.name} · ${NearbyFeed.placeDistance(pick.meters)}", style = HomewardType.Label, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(HomeText.placeLine(pick.place), style = HomewardType.Small)
        }
        trailing()
    }
}

// More: one-line rows for everything else Home offers.
@Composable
fun ColumnScope.MoreDrawer(onContacts: () -> Unit) {
    MoreRow("Who gets your SOS", onContacts)
}

@Composable
private fun MoreRow(label: String, onClick: () -> Unit) {
    Text(label, style = HomewardType.Label,
        modifier = Modifier.fillMaxWidth().pictureBox(RoundedCornerShape(22.dp), step = true).clickable(role = Role.Button, onClick = onClick).padding(horizontal = 14.dp, vertical = 12.dp))
}

@Composable
private fun QuickAction(label: String, icon: ImageVector, tint: Color, modifier: Modifier, onClick: () -> Unit) {
    Row(
        modifier.pictureBox(RoundedCornerShape(18.dp), step = true).clickable(role = Role.Button, onClick = onClick).padding(horizontal = 8.dp, vertical = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, null, tint = tint, modifier = Modifier.size(20.dp))
        Text(label, style = HomewardType.Label)
    }
}
