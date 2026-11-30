package app.homeward.features.contacts

import android.content.Intent
import android.provider.ContactsContract.CommonDataKinds.Phone
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ExpandLess
import androidx.compose.material.icons.outlined.ExpandMore
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import app.homeward.app.AppServices
import app.homeward.contacts.PhoneNumber
import app.homeward.contacts.TrustedContact
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.LinkButton
import app.homeward.design.components.PictureField
import app.homeward.design.components.QuietButton
import app.homeward.design.components.pictureBox

// One person who gets the SOS, as on the website: a tinted tile with their initial, the name, the number, "Remove".
// For setup; the People screen shows only the name until she taps (below). `index` picks the tile's tint (blue, amber, green in turn).
@Composable
fun PersonCard(contact: TrustedContact, index: Int, onRemove: () -> Unit) {
    val (tile, ink) = listOf(HomewardColors.PrimaryTint to HomewardColors.Primary, HomewardColors.AmberTint to HomewardColors.Amber, HomewardColors.GreenTint to HomewardColors.Green)[index % 3]
    Row(
        Modifier.fillMaxWidth().pictureBox(RoundedCornerShape(22.dp)).padding(start = 14.dp, end = 12.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(Modifier.size(40.dp).background(tile, RoundedCornerShape(12.dp)), contentAlignment = Alignment.Center) {
            Text(contact.initial, style = HomewardType.Label, fontWeight = FontWeight.SemiBold, color = ink)
        }
        Column(Modifier.weight(1f)) {
            Text(contact.name, style = HomewardType.Label, maxLines = 1)
            Text(contact.phone, style = HomewardType.Small, maxLines = 1)
        }
        LinkButton("Remove", color = HomewardColors.Primary, onClick = onRemove)
    }
}

// The people on the People screen, "Choose from contacts" and "Add person". A person's number and "Remove" show
// when she taps them; the form shows when she taps "Add person". `onChange` saves.
@Composable
fun ContactsEditor(contacts: List<TrustedContact>, onChange: (List<TrustedContact>) -> Unit) {
    var open by remember { mutableStateOf<TrustedContact?>(null) } // the person whose number is showing
    var adding by remember { mutableStateOf(false) }
    var name by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var error by remember { mutableStateOf("") }
    val people by rememberUpdatedState(contacts)

    fun closeForm() { name = ""; phone = ""; error = ""; adding = false }
    fun add(who: String, number: String) { onChange(people + TrustedContact(who.trim(), PhoneNumber.clean(number))); closeForm() }

    // "Choose from contacts": Android's own contact picker. No contacts permission needed,
    // we only get the one person picked. Numbers with a country code are added straight away;
    // others open the form so she can add the code.
    val context = LocalContext.current
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val uri = result.data?.data ?: return@rememberLauncherForActivityResult
        context.contentResolver.query(uri, arrayOf(Phone.DISPLAY_NAME, Phone.NUMBER), null, null, null)?.use { c ->
            if (!c.moveToFirst()) return@use
            val pickedPhone = c.getString(1).orEmpty()
            val pickedName = c.getString(0).orEmpty().ifBlank { pickedPhone }
            if (PhoneNumber.isValid(pickedPhone)) add(pickedName, pickedPhone)
            else { name = pickedName; phone = pickedPhone; error = ADD_ERROR; adding = true }
        }
    }

    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        contacts.forEach { c -> PersonRow(c, open == c, onTap = { open = if (open == c) null else c }, onRemove = { onChange(contacts - c) }) }
        QuietButton("Choose from contacts") { picker.launch(Intent(Intent.ACTION_PICK, Phone.CONTENT_URI)) }
        if (!adding) QuietButton("Add person") { adding = true }
        else {
            val focus = remember { FocusRequester() }
            LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
            PictureField(name, { name = it.take(80); error = "" }, "Their name, e.g. Mom", Modifier.focusRequester(focus), says = "Their name",
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words))
            PictureField(phone, { phone = it.take(24); error = "" }, "Phone with country code, e.g. +972…", says = "Their phone number", keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone))
            Column(Modifier.semantics { liveRegion = LiveRegionMode.Polite }) {
                if (error.isNotEmpty()) Text(error, style = HomewardType.Small, color = HomewardColors.Red)
            }
            QuietButton("Add") {
                when {
                    name.isBlank() -> error = "Type their name, like Mom."
                    !PhoneNumber.isValid(phone) -> error = ADD_ERROR
                    else -> add(name, phone)
                }
            }
            LinkButton("Cancel", color = HomewardColors.TextMuted) { closeForm() }
        }
    }
}

@Composable
private fun PersonRow(contact: TrustedContact, open: Boolean, onTap: () -> Unit, onRemove: () -> Unit) {
    Column(Modifier.fillMaxWidth().pictureBox(RoundedCornerShape(22.dp))) {
        Row(
            Modifier.fillMaxWidth().clickable(onClickLabel = if (open) "Hide the number" else "Show the number", role = Role.Button, onClick = onTap)
                .semantics { stateDescription = if (open) "Expanded" else "Collapsed" }
                .heightIn(min = 52.dp).padding(horizontal = 16.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(contact.name, style = HomewardType.Label, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            Icon(if (open) Icons.Outlined.ExpandLess else Icons.Outlined.ExpandMore, null, tint = HomewardColors.TextMuted, modifier = Modifier.size(20.dp))
        }
        if (open) Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(contact.phone, style = HomewardType.Small, modifier = Modifier.weight(1f))
            LinkButton("Remove", color = HomewardColors.Red, onClick = onRemove)
        }
    }
}

private const val ADD_ERROR = "Use the full number with country code, like +12025550101."
