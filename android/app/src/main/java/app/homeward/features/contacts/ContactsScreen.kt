package app.homeward.features.contacts

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.PrimaryButton

// "Your people" (People on Home's bar), laid out like the website's: her first name, who gets her SOS, the form to
// add someone, and Done. The name and how messages refer to her: ProfileEditor.kt. The list + form: ContactsEditor.kt.
@Composable
fun ContactsScreen(onBack: () -> Unit) {
    Column(Modifier.fillMaxSize().background(HomewardColors.Background).systemBarsPadding().imePadding().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        BackTitle("Your people", onBack)
        ProfileEditor()
        Text("Who gets your SOS", style = HomewardType.Heading, modifier = Modifier.padding(top = 6.dp))
        // When her location is shared, and with whom: this stays.
        Text("Only these people see your exact location: during an SOS you start, or in an \"I'm OK\" if you turned that on.", style = HomewardType.Small)
        ContactsEditor()
        ShareLinkButton()
        PrimaryButton("Done", Modifier.padding(top = 6.dp), onClick = onBack)
    }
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
