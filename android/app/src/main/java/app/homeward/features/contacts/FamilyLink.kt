package app.homeward.features.contacts

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import app.homeward.app.AppServices
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.PrimaryButton
import app.homeward.design.components.QuietButton

// Her link, in the two places that give it out. Her people must open it and turn on alerts, or no alert can reach
// them. Beacon itself sends no text messages: she picks the app and the people.

// The message with the link in it, or null when this phone has never been online to make one.
private fun message(): String? {
    val profile = AppServices.profile.load()
    return AppServices.incidentSync.makeFamilyLink(profile, AppServices.packHere())?.let { FamilyLinkText.message(profile.name, it) }
}

// The People screen: opens Android's share sheet.
@Composable
fun ShareLink(hasPeople: Boolean) {
    val context = LocalContext.current
    val paused by AppServices.alertPause.paused.collectAsState()
    var problem by remember { mutableStateOf("") }
    LinkBlock(problem, paused, button = {
        PrimaryButton(FamilyLinkText.SHARE) {
            val text = if (hasPeople) message() else null
            problem = if (!hasPeople) FamilyLinkText.NOBODY else if (text == null) FamilyLinkText.NO_LINK else ""
            if (text != null) context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))
        }
    })
}

// Setup: one button that copies the message.
@Composable
fun CopyLink() {
    val context = LocalContext.current
    val paused by AppServices.alertPause.paused.collectAsState()
    var problem by remember { mutableStateOf("") }
    var copied by remember { mutableStateOf(false) }
    LinkBlock(problem, paused, button = {
        QuietButton(if (copied) FamilyLinkText.COPIED else FamilyLinkText.COPY) {
            val text = message()
            problem = if (text == null) FamilyLinkText.NO_LINK else ""
            if (text != null) {
                (context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("Beacon", text))
                copied = true
            }
        }
    })
}

@Composable
private fun LinkBlock(problem: String, paused: Boolean, button: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        button()
        Column(Modifier.semantics { liveRegion = LiveRegionMode.Polite }) {
            if (problem.isNotEmpty()) Text(problem, style = HomewardType.Small, color = HomewardColors.Red)
        }
        Text(FamilyLinkText.line(paused, AppServices.locationSharing.onCheckIn), style = HomewardType.Small)
    }
}
