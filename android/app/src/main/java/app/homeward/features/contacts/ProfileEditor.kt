package app.homeward.features.contacts

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardCapitalization
import app.homeward.design.components.Chip
import app.homeward.design.components.PictureField
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import app.homeward.app.AppServices
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.profile.Pronoun

// "Your first name" and how messages should refer to you. Shown above the contacts list on the People screen
// (onboarding asks only the name). Saves on every change. The default uses the name only: no pronoun is assumed.
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ProfileEditor() {
    var profile by remember { mutableStateOf(AppServices.profile.load()) }
    fun save(next: app.homeward.profile.UserProfile) { profile = next; AppServices.profile.save(next) }

    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        PictureField(profile.name, { save(profile.copy(name = it.take(80))) }, "Your first name", keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words))
        Text("In messages, refer to me as", style = HomewardType.Small)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            listOf(Pronoun.UseName to "my name", Pronoun.She to "she", Pronoun.He to "he", Pronoun.They to "they").forEach { (pronoun, label) ->
                // The chosen one turns blue. A group of radio buttons to TalkBack.
                Chip(label, on = profile.pronoun == pronoun, role = Role.RadioButton) { save(profile.copy(pronoun = pronoun)) }
            }
        }
    }
}
