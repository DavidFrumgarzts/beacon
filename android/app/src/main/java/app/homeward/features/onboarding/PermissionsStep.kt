package app.homeward.features.onboarding

import android.Manifest
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.IconCircle
import app.homeward.design.components.PrimaryButton
import app.homeward.design.components.pictureBox

// "One more thing": what the notification permission is for, then Android asks for it.
// A picture screen like the rest of setup.
// (Location is asked on the first intro screen, IntroStep.kt, so it is not asked again here.)
// Moving on works either way; the app falls back gracefully if one is denied.
@Composable
fun PermissionsStep(onNext: () -> Unit) {
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { onNext() }
    val page = IntroPages.all[1]
    PictureStep(
        page.tint, page.shape, page.description, scrolls = true, mirrored = true,
        picture = { page.layers.forEach { Image(painterResource(picture(page.art, it)), contentDescription = null, modifier = Modifier.fillMaxWidth().aspectRatio(INTRO_PICTURE_RATIO)) } },
    ) {
        IntroWords("One more thing\nBeacon needs")
        Spacer(Modifier.height(20.dp))
        RowsBox {
            Reason(Icons.Outlined.Notifications, "Notifications", "So Beacon can show it is on during an SOS. It says nothing private on your lock screen.")
        }
        Spacer(Modifier.height(10.dp))
        PrimaryButton("Allow") {
            // Before Android 13 there is nothing to ask for.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) ask.launch(arrayOf(Manifest.permission.POST_NOTIFICATIONS)) else onNext()
        }
    }
}

// SHARED with "Getting <city> ready": one white outlined box of rows with a dark line between them.
@Composable
internal fun RowsBox(content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxWidth().pictureBox(RoundedCornerShape(22.dp)).padding(horizontal = 16.dp, vertical = 4.dp), content = content)
}

@Composable
internal fun RowLine() = Box(Modifier.fillMaxWidth().height(2.dp).background(HomewardColors.Text))

@Composable
private fun Reason(icon: ImageVector, title: String, detail: String) {
    Row(Modifier.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        IconCircle(icon, size = 36)
        Column { Text(title, style = HomewardType.Label); Text(detail, style = HomewardType.Small) }
    }
}
