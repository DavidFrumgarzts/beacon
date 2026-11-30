package app.homeward.features.contacts

import android.content.Intent
import android.provider.ContactsContract.CommonDataKinds.Phone
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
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
// Shared by the People screen and onboarding. `index` picks the tile's tint (blue, amber, green in turn).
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

// The list + "add person" form on the People screen. Saves on every change.
@Composable
fun ContactsEditor() {
    var contacts by remember { mutableStateOf(AppServices.contacts.all()) }
    var name by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var error by remember { mutableStateOf("") }

    fun save(list: List<TrustedContact>) { contacts = list; AppServices.contacts.save(list) }

    // "Choose from contacts": Android's own contact picker. No contacts permission needed,
    // we only get the one person picked. Numbers with a country code are added straight away;
    // others go into the form so the user can add the code.
    val context = LocalContext.current
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val uri = result.data?.data ?: return@rememberLauncherForActivityResult
        context.contentResolver.query(uri, arrayOf(Phone.DISPLAY_NAME, Phone.NUMBER), null, null, null)?.use { c ->
            if (!c.moveToFirst()) return@use
            val pickedName = c.getString(0).orEmpty()
            val pickedPhone = c.getString(1).orEmpty()
            if (PhoneNumber.isValid(pickedPhone)) save(contacts + TrustedContact(pickedName, PhoneNumber.clean(pickedPhone)))
            else { name = pickedName; phone = pickedPhone; error = ADD_ERROR }
        }
    }

    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        contacts.forEachIndexed { i, c -> PersonCard(c, i, onRemove = { save(contacts - c) }) }
        PictureField(name, { name = it.take(80); error = "" }, "Name (Mom, a friend…)", says = "Their name", keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words))
        PictureField(phone, { phone = it.take(24); error = "" }, "Phone with country code, +1 212 555 0100", says = "Their phone number", keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone))
        Column(Modifier.semantics { liveRegion = LiveRegionMode.Polite }) {
            if (error.isNotEmpty()) Text(error, style = HomewardType.Small, color = HomewardColors.Red, modifier = Modifier.padding(horizontal = 2.dp))
            LinkButton("+ Add person", color = HomewardColors.Primary) {
                if (name.isBlank() || !PhoneNumber.isValid(phone)) error = ADD_ERROR
                else { save(contacts + TrustedContact(name.trim(), PhoneNumber.clean(phone))); name = ""; phone = ""; error = "" }
            }
        }
        QuietButton("Choose from contacts") { picker.launch(Intent(Intent.ACTION_PICK, Phone.CONTENT_URI)) }
    }
}

private const val ADD_ERROR = "Add a name and a phone number that starts with + and the country code."
