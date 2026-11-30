package app.homeward.design.components

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.unit.dp
import app.homeward.design.HomewardColors

// The "picture look" for boxes and buttons, the same as the website: a 2 dp dark outline and flat color.
// With `step`, the box stands on a solid 3 dp dark step (for things she can press). No blur, no gradients.
// Put `clickable` after it, so the press highlight stays inside the shape.
fun Modifier.pictureBox(shape: Shape, color: Color = HomewardColors.Surface, step: Boolean = false): Modifier {
    val base = if (!step) this else padding(bottom = 3.dp).drawBehind {
        translate(top = 3.dp.toPx()) { drawOutline(shape.createOutline(size, layoutDirection, this), HomewardColors.Text) }
    }
    return base.clip(shape).background(color).border(2.dp, HomewardColors.Text, shape)
}
