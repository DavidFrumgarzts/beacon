package app.homeward.features.contacts

import android.content.Intent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import app.homeward.app.AppServices
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.QuietButton

// Opens Android's share sheet with the family link. Her people must open it and turn on alerts, or no SOS can
// reach them. Beacon itself sends no text messages: she picks the app and the people.
@Composable
fun ShareLinkButton() {
    val context = LocalContext.current
    var note by remember { mutableStateOf("") }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        QuietButton("Share the family link") {
            val link = AppServices.incidentSync.makeFamilyLink(AppServices.profile.load(), AppServices.packHere())
            if (link == null) { note = "Beacon needs a connection once to make the link."; return@QuietButton }
            note = ""
            val name = AppServices.profile.load().name.trim()
            val text = "${name.ifEmpty { "I" }} added you to Beacon. Open this link and tap \"Get alerts on this phone\" to get ${if (name.isEmpty()) "my" else "$name's"} SOS: $link"
            context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))
        }
        Text(note.ifEmpty { "They only get your SOS after they open it and turn on alerts." }, style = HomewardType.Small,
            color = if (note.isEmpty()) HomewardColors.TextMuted else HomewardColors.Red)
    }
}
