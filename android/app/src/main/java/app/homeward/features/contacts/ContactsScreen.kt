package app.homeward.features.contacts

import android.text.format.DateFormat
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material.icons.outlined.Pause
import androidx.compose.material.icons.outlined.PlayArrow
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import app.homeward.app.AppServices
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.PictureField
import java.util.Date

// People (on Home's bar), the same screen as the iPhone's: her first name, "Share your link" with one line about it,
// the people, and whether the last alert was really sent. The menu pauses the automatic alerts; this app has no way
// to turn the link off. The people and the form: ContactsEditor.kt. The link: FamilyLink.kt.
@Composable
fun ContactsScreen(onBack: () -> Unit) {
    var profile by remember { mutableStateOf(AppServices.profile.load()) }
    var contacts by remember { mutableStateOf(AppServices.contacts.all()) }
    Column(Modifier.fillMaxSize().background(HomewardColors.Background).systemBarsPadding().imePadding().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { BackTitle("People", onBack) }
            AlertsMenu()
        }
        PictureField(profile.name, { profile = profile.copy(name = it.take(80)); AppServices.profile.save(profile) }, "Your first name",
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words))
        ShareLink(hasPeople = contacts.isNotEmpty())
        ContactsEditor(contacts, onChange = { contacts = it; AppServices.contacts.save(it) })
        LastAlertLine()
    }
}

@Composable
private fun AlertsMenu() {
    val paused by AppServices.alertPause.paused.collectAsState()
    var open by remember { mutableStateOf(false) }
    Box {
        Icon(Icons.Outlined.MoreHoriz, "Automatic alerts", tint = HomewardColors.Text,
            modifier = Modifier.clip(RoundedCornerShape(50)).clickable(role = Role.Button) { open = true }.padding(10.dp).size(24.dp))
        DropdownMenu(open, onDismissRequest = { open = false }, containerColor = HomewardColors.Surface) {
            DropdownMenuItem(
                text = { Text(if (paused) "Resume automatic alerts" else "Pause automatic alerts", style = HomewardType.Label) },
                leadingIcon = { Icon(if (paused) Icons.Outlined.PlayArrow else Icons.Outlined.Pause, null, tint = HomewardColors.Text) },
                onClick = { open = false; AppServices.alertPause.set(!paused) },
            )
        }
    }
}

// Whether the last alert really reached anyone, or that one is still on this phone.
@Composable
private fun LastAlertLine() {
    val context = LocalContext.current
    val waiting by AppServices.familyAlerts.waitingFor.collectAsState()
    val last by AppServices.familyAlerts.last.collectAsState()
    val text = waiting?.let { "Waiting for internet: ${it.what}" }
        ?: last?.let { "Last alert, ${DateFormat.getTimeFormat(context).format(Date(it.at))}: ${it.what}. ${it.status}." }
    if (text != null) Text(text, style = HomewardType.Small)
}

// A back arrow on the same line as the screen's title (People, the scan check, the SOS note).
@Composable
fun BackTitle(title: String, onBack: () -> Unit, backSays: String = "Back") {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Icon(Icons.AutoMirrored.Outlined.ArrowBack, backSays, tint = HomewardColors.Text,
            modifier = Modifier.offset(x = (-10).dp).clip(RoundedCornerShape(50)).clickable(role = Role.Button, onClick = onBack).padding(10.dp).size(24.dp))
        Text(title, style = HomewardType.Title, modifier = Modifier.offset(x = (-10).dp))
    }
}
