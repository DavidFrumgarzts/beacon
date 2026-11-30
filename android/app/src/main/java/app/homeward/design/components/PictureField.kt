package app.homeward.design.components

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType

// The text field in the website's picture look: white, a 2 dp dark outline, the hint inside it in grey.
// `says` is what TalkBack calls it (the hint, if not given).
@Composable
fun PictureField(
    value: String, onChange: (String) -> Unit, hint: String, modifier: Modifier = Modifier, says: String = hint,
    enabled: Boolean = true, singleLine: Boolean = true, textStyle: TextStyle = HomewardType.Body,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default, keyboardActions: KeyboardActions = KeyboardActions.Default,
) {
    BasicTextField(
        value, onChange, singleLine = singleLine, enabled = enabled, textStyle = textStyle, cursorBrush = SolidColor(HomewardColors.Primary),
        keyboardOptions = keyboardOptions, keyboardActions = keyboardActions,
        modifier = modifier.fillMaxWidth().semantics { contentDescription = says },
        decorationBox = { field ->
            Box(Modifier.fillMaxWidth().pictureBox(RoundedCornerShape(16.dp)).heightIn(min = 56.dp).padding(horizontal = 16.dp, vertical = 12.dp), contentAlignment = Alignment.CenterStart) {
                if (value.isEmpty()) Text(hint, style = textStyle, color = HomewardColors.TextMuted, maxLines = if (singleLine) 1 else 3)
                field()
            }
        },
    )
}
