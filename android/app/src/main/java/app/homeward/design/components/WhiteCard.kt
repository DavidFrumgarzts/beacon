package app.homeward.design.components

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp

// The flat white rounded card used for most blocks (rows, contacts, answers), in the website's picture look:
// a 2 dp dark outline, no shadow.
@Composable
fun WhiteCard(modifier: Modifier = Modifier, padding: Int = 16, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier.pictureBox(RoundedCornerShape(22.dp)).padding(padding.dp), content = content)
}
