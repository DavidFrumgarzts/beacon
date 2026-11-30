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
import androidx.compose.material.icons.outlined.CameraAlt
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.Phone
import androidx.compose.material.icons.outlined.Place
import androidx.compose.material.icons.outlined.Translate
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.*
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
import app.homeward.app.AppServices
import app.homeward.design.components.WithDetails
import app.homeward.design.components.pictureBox
import app.homeward.design.components.picturePress
import app.homeward.features.nearhelp.NearHelp
import app.homeward.features.safeplace.SafePlacePicker
import app.homeward.features.scancheck.SCAN_ABOUT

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
// `place` is null when nothing is saved near where she is (far from the pack's city, nearhelp/): it says so plainly.
// `police` is the button's words: "Police 911", or "Police 190 (Brazil)" when only another country's number is saved.
@Composable
fun ColumnScope.HelpDrawer(police: String, place: SafePlacePicker.Pick?, onPlace: () -> Unit, onImOk: () -> Unit, onPolice: () -> Unit) {
    if (place != null) PlaceCard(place, Modifier.picturePress(RoundedCornerShape(22.dp), onClickLabel = "Show on the map", onClick = onPlace))
    else Text(NearHelp.NONE, style = HomewardType.Small, color = HomewardColors.Text,
        modifier = Modifier.fillMaxWidth().pictureBox(RoundedCornerShape(22.dp)).padding(14.dp))
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        QuickAction("I'm OK", Icons.Outlined.Check, HomewardColors.Green, Modifier.weight(1f).fillMaxHeight(), onImOk)
        QuickAction(police, Icons.Outlined.Phone, HomewardColors.Red, Modifier.weight(1f).fillMaxHeight(), onPolice)
    }
}

// A place to get help: its picture, "name · distance" and "Police · open 24 hours".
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

// More: what Home has that isn't on the bar. Scan and where she is staying, as on the iPhone. The ambulance call, the embassy call and the local phrases come from
// the saved pack (the last two only when she is in its city); the switch is her choice about "I'm OK".
// Tapping a row opens it. Scan has a description behind the info button beside it. What the switch shares, and the
// calls, are always in view.
@Composable
fun ColumnScope.MoreDrawer(onScan: () -> Unit, stay: String?, onStay: () -> Unit, ambulance: String, onAmbulance: () -> Unit, embassy: String?, onEmbassy: () -> Unit, phrases: Boolean, onPhrases: () -> Unit) {
    WithDetails("Scan", SCAN_ABOUT) { MoreRow("Scan", Icons.Outlined.CameraAlt, HomewardColors.Primary, onScan) }
    MoreRow(stay ?: HomeText.ADD_STAY, Icons.Outlined.Home, HomewardColors.Primary, onStay)
    MoreRow(ambulance, Icons.Outlined.Phone, HomewardColors.Red, onAmbulance)
    if (embassy != null) MoreRow(embassy, Icons.Outlined.Phone, HomewardColors.Primary, onEmbassy)
    if (phrases) MoreRow("Phrases to show someone", Icons.Outlined.Translate, HomewardColors.Primary, onPhrases)
    ShareLocationSwitch()
}

@Composable
private fun MoreRow(label: String, icon: ImageVector, tint: Color, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().picturePress(RoundedCornerShape(22.dp), onClick = onClick).padding(horizontal = 14.dp, vertical = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, null, tint = tint, modifier = Modifier.size(20.dp))
        Text(label, style = HomewardType.Label, maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

// Her choice: may "I'm OK" include where she is? Off by default; an SOS always includes it.
@Composable
fun ShareLocationSwitch(modifier: Modifier = Modifier) {
    var share by remember { mutableStateOf(AppServices.locationSharing.onCheckIn) }
    Row(
        modifier.fillMaxWidth().pictureBox(RoundedCornerShape(22.dp))
            .toggleable(share, role = Role.Switch) { share = it; AppServices.locationSharing.onCheckIn = it }.padding(start = 14.dp, end = 10.dp, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Column(Modifier.weight(1f)) {
            Text("Add my location to \"I'm OK\"", style = HomewardType.Label)
            Text("Off: \"I'm OK\" says nothing about where you are.", style = HomewardType.Small)
        }
        Switch(share, null, colors = SwitchDefaults.colors(checkedTrackColor = HomewardColors.Primary, checkedBorderColor = HomewardColors.Text,
            uncheckedTrackColor = HomewardColors.Surface, uncheckedBorderColor = HomewardColors.Text, uncheckedThumbColor = HomewardColors.Text))
    }
}

@Composable
private fun QuickAction(label: String, icon: ImageVector, tint: Color, modifier: Modifier, onClick: () -> Unit) {
    Row(
        modifier.picturePress(RoundedCornerShape(18.dp), onClick = onClick).padding(horizontal = 8.dp, vertical = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, null, tint = tint, modifier = Modifier.size(20.dp))
        Text(label, style = HomewardType.Label, maxLines = 2)
    }
}
