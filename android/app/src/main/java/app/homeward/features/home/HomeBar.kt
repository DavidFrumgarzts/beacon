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
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.Group
import androidx.compose.material.icons.outlined.Support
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
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardFonts
import app.homeward.design.HomewardType
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// The one bar at the bottom of Home, like a maps app: Help, People, SOS (the round red button in the middle),
// Home, More. Home (a house) shows the walk to where she is staying. Help and More open a drawer above the bar (HomeDrawers.kt); the open one's label is underlined.
// In the walking view (`guide`) the same bar says how far is left and has End; SOS is the same button in the same
// place, so a hold isn't lost when the bar changes.
// Very large text settings are held to 1.3x inside the bar so the five labels always fit.
@Composable
fun HomeBar(
    open: HomeDrawer,
    sosActive: Boolean,          // an SOS is already running: the button opens it instead of starting one
    onHelp: () -> Unit,
    onPeople: () -> Unit,
    onSos: () -> Unit,
    goingHome: Boolean,          // a route is being worked out or followed: the house waits, or it would replace it
    onHome: () -> Unit,
    onMore: () -> Unit,
    guide: Guide? = null,
    onEnd: () -> Unit = {},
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
            // 20 dp taller than the bar: the SOS button stands that much above it.
            Box(Modifier.fillMaxWidth().height(86.dp)) {
                val shape = RoundedCornerShape(24.dp)
                Row(
                    Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(66.dp).shadow(10.dp, shape).background(HomewardColors.Text, shape).padding(horizontal = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (guide != null) Walking(guide, onEnd) else {
                        BarTab("Help", "Help near you", Icons.Outlined.Support, open == HomeDrawer.Help, Modifier.weight(1f), onHelp)
                        BarTab("People", "People who get your SOS", Icons.Outlined.Group, false, Modifier.weight(1f), onPeople)
                        Spacer(Modifier.weight(1f)) // SOS stands here
                        BarTab("Home", "Shows the way back to where you're staying", Icons.Outlined.Home, false, Modifier.weight(1f), onHome, enabled = !goingHome)
                        BarTab("More", "More", Icons.Outlined.MoreHoriz, open == HomeDrawer.More, Modifier.weight(1f), onMore)
                    }
                }
                SosButton(sosActive, onSos, onTip = { tip = it }, Modifier.align(Alignment.TopCenter))
            }
        }
    }
}

// What the bar says in the walking view: "650 m" and "8 min", or where she is going when that isn't known.
data class Guide(val place: String, val distance: String?, val minutes: String?, val arrived: Boolean)

// What is left on one side of SOS, End on the other, with room between so neither is hit by mistake.
@Composable
private fun RowScope.Walking(guide: Guide, onEnd: () -> Unit) {
    val says = if (guide.distance != null) "${guide.distance}, ${guide.minutes} left to ${guide.place}" else guide.place
    Column(Modifier.weight(1f).padding(start = 12.dp).clearAndSetSemantics { contentDescription = says }) {
        Text(guide.distance ?: guide.place, style = if (guide.distance != null) HomewardType.Heading else HomewardType.Label,
            color = Color.White, maxLines = if (guide.distance != null) 1 else 2, overflow = TextOverflow.Ellipsis)
        if (guide.minutes != null) Text(guide.minutes, style = HomewardType.Label, color = Color.White.copy(alpha = 0.82f), maxLines = 1)
    }
    Spacer(Modifier.width(96.dp)) // SOS stands here
    Box(Modifier.weight(1f).padding(end = 6.dp), contentAlignment = Alignment.CenterEnd) {
        Box(
            Modifier.clip(CircleShape).background(Color.White).clickable(role = Role.Button, onClickLabel = "End the walk, and its alert if you're late", onClick = onEnd)
                .heightIn(min = 48.dp).padding(horizontal = 18.dp),
            contentAlignment = Alignment.Center,
        ) { Text(if (guide.arrived) "Done" else "End", style = HomewardType.Label, maxLines = 1) }
    }
}

@Composable
private fun BarTab(label: String, says: String, icon: ImageVector, on: Boolean, modifier: Modifier, onClick: () -> Unit, enabled: Boolean = true) {
    Column(
        modifier.fillMaxHeight().clip(RoundedCornerShape(18.dp)).clickable(enabled = enabled, role = Role.Tab, onClick = onClick)
            .clearAndSetSemantics { contentDescription = says; role = Role.Tab; selected = on; if (enabled) onClick { onClick(); true } else disabled() }
            .alpha(if (!enabled) 0.4f else if (on) 1f else 0.82f),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterVertically),
    ) {
        Icon(icon, null, tint = Color.White, modifier = Modifier.size(20.dp))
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
    val label = if (active) "SOS is on · tap to open" else "Hold for SOS · needs internet"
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
