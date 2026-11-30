package app.homeward.features.home

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CameraAlt
import androidx.compose.material.icons.outlined.Group
import androidx.compose.material.icons.outlined.HealthAndSafety
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardFonts
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// The one bar at the bottom of Home, like a maps app: Help, People, SOS (the round red button in the middle),
// Scan, More. Help and More open a drawer above the bar (HomeDrawers.kt); the open one's label is underlined.
// Very large text settings are held to 1.3x inside the bar so the five labels always fit.
@Composable
fun HomeBar(
    open: HomeDrawer,
    sosActive: Boolean,          // an SOS is already running: the button opens it instead of starting one
    onHelp: () -> Unit,
    onPeople: () -> Unit,
    onSos: () -> Unit,
    onScan: () -> Unit,
    onMore: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val density = LocalDensity.current
    // "Keep holding to send" (she let go of SOS too early) has its own line above the bar, so whatever card is
    // open over the bar moves up to make room and the two never overlap.
    var tip by remember { mutableStateOf(false) }
    LaunchedEffect(tip) { if (tip) { delay(2500); tip = false } }
    CompositionLocalProvider(LocalDensity provides Density(density.density, density.fontScale.coerceAtMost(1.3f))) {
        Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            if (tip) Text("Keep holding to send", maxLines = 1, softWrap = false,
                style = TextStyle(fontFamily = HomewardFonts.Body, fontSize = 12.sp, lineHeight = 16.sp, fontWeight = FontWeight.Medium, color = Color.White),
                modifier = Modifier.background(HomewardColors.Text, RoundedCornerShape(50)).padding(horizontal = 12.dp, vertical = 6.dp))
            // 26 dp taller than the bar: the SOS button stands that much above it.
            Box(Modifier.fillMaxWidth().height(92.dp)) {
                val shape = RoundedCornerShape(24.dp)
                Row(
                    Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(66.dp).shadow(10.dp, shape).background(HomewardColors.Text, shape).padding(horizontal = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    BarTab("Help", "Help near you", Icons.Outlined.HealthAndSafety, open == HomeDrawer.Help, Modifier.weight(1f), onHelp)
                    BarTab("People", "People who get your SOS", Icons.Outlined.Group, false, Modifier.weight(1f), onPeople)
                    Spacer(Modifier.weight(1f)) // SOS stands here
                    BarTab("Scan", "Scan a price, a meter or an exchange board", Icons.Outlined.CameraAlt, false, Modifier.weight(1f), onScan)
                    BarTab("More", "More", Icons.Outlined.MoreHoriz, open == HomeDrawer.More, Modifier.weight(1f), onMore)
                }
                SosButton(sosActive, onSos, onTip = { tip = it }, Modifier.align(Alignment.TopCenter))
            }
        }
    }
}

@Composable
private fun BarTab(label: String, says: String, icon: ImageVector, on: Boolean, modifier: Modifier, onClick: () -> Unit) {
    Column(
        modifier.fillMaxHeight().clip(RoundedCornerShape(18.dp)).clickable(role = Role.Tab, onClick = onClick)
            .clearAndSetSemantics { contentDescription = says; role = Role.Tab; selected = on; onClick { onClick(); true } }
            .alpha(if (on) 1f else 0.82f),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterVertically),
    ) {
        Icon(icon, null, tint = Color.White, modifier = Modifier.size(23.dp))
        Text(label, maxLines = 1, softWrap = false, style = TextStyle(fontFamily = HomewardFonts.Body, fontSize = 11.sp, lineHeight = 14.sp, fontWeight = FontWeight.Medium, color = Color.White,
            textDecoration = if (on) TextDecoration.Underline else null))
    }
}

// SOS: round and red, the only red thing on Home. It fires only after a 1.5 s hold, so it can't go off in a pocket:
// a darker fill grows while she holds, letting go early cancels and says "Keep holding to send" (`onTip`, shown by HomeBar).
// With TalkBack on, a double tap activates it (a timed hold is hard to do with a screen reader).
@Composable
private fun SosButton(active: Boolean, onSos: () -> Unit, onTip: (Boolean) -> Unit, modifier: Modifier = Modifier, holdMillis: Int = 1500) {
    val fill = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    val haptics = LocalHapticFeedback.current
    val label = if (active) "SOS is on · tap to open" else "Hold for SOS · works with no signal"
    Box(modifier, contentAlignment = Alignment.TopCenter) {
        Box(
            Modifier.size(72.dp)
                .drawBehind { drawCircle(HomewardColors.Text, center = center + Offset(0f, 3.dp.toPx())) } // the solid step under it
                .clip(CircleShape).background(HomewardColors.Red).border(4.dp, Color.White, CircleShape)
                .semantics(mergeDescendants = true) {
                    role = Role.Button
                    contentDescription = label
                    onClick(label = if (active) "open" else "start") { onSos(); true }
                }
                .then(
                    if (active) Modifier.clickable(onClick = onSos)
                    else Modifier.pointerInput(Unit) {
                        detectTapGestures(onPress = {
                            onTip(false)
                            val holding = scope.launch {
                                fill.animateTo(1f, tween(holdMillis, easing = LinearEasing))
                                haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                                onSos()
                                fill.snapTo(0f)
                            }
                            tryAwaitRelease()
                            if (holding.isActive) { holding.cancel(); onTip(true); fill.animateTo(0f, tween(150)) } // let go too early
                        })
                    }
                )
                .drawBehind { drawCircle(Color.Black.copy(alpha = 0.28f), radius = size.minDimension / 2 * fill.value) },
            contentAlignment = Alignment.Center,
        ) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text("SOS", maxLines = 1, style = TextStyle(fontFamily = HomewardFonts.Display, fontSize = 17.sp, lineHeight = 20.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.3.sp, color = Color.White))
                Text(if (active) "on" else "hold", maxLines = 1, style = TextStyle(fontFamily = HomewardFonts.Body, fontSize = 10.sp, lineHeight = 12.sp, fontWeight = FontWeight.Medium, color = Color.White.copy(alpha = 0.9f)))
            }
        }
    }
}
