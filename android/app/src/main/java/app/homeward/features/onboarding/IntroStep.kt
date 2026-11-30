package app.homeward.features.onboarding

import android.Manifest
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.DrawableRes
import androidx.compose.animation.core.EaseOut
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.homeward.R
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

// The first thing a new user sees: four tinted screens she swipes through, one picture each (pages, words and
// numbers: IntroPages.kt; the same screens as the website, web/live/js/intro.js).
// While she swipes, the background blends into the next tint and each picture's layers slide at different speeds.
// Bottom left: "Skip" on the first screen, back on the others. Bottom right: next; on the last screen it finishes.
// A screen that needs something asks right there, in words on the button: the first asks Android for her location
// (and goes on whatever she answers), the last leads into adding her people.
// With the phone's "remove animations" setting on, the layers neither slide nor fade.
@Composable
fun IntroStep(startPage: Int = 0, onDone: () -> Unit, onSkip: () -> Unit) {
    val pages = IntroPages.all
    val pager = rememberPagerState(initialPage = startPage) { pages.size }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val still = remember { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    // Which pictures have already faded in (a picture fades in once, not every time she comes back to it).
    val seen = remember { mutableStateListOf(*Array(pages.size) { false }) }
    val go = { page: Int -> scope.launch { pager.animateScrollToPage(page) }; Unit }
    val forward = { if (pager.currentPage >= pages.lastIndex) onDone() else go(pager.currentPage + 1) }

    // "Allow location": Android's own question. Refused -> one line under the text for a moment, then on.
    var asking by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf("") }
    val askLocation = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { answers ->
        asking = false
        if (answers.values.any { it }) forward()
        else scope.launch {
            val asked = pager.currentPage
            note = IntroPages.LOCATION_OFF_NOTE
            delay(IntroPages.NOTE_MS)
            if (pager.currentPage == asked) forward()
        }
    }

    BackHandler(enabled = pager.currentPage > 0) { go(pager.currentPage - 1) }

    Box(Modifier.fillMaxSize().drawBehind { drawRect(IntroPages.tintAt(pager.position)) }.systemBarsPadding()) {
        HorizontalPager(pager, Modifier.fillMaxSize()) { n -> IntroPageView(pages[n], n, pager, still, seen, note = if (pages[n].needs == IntroNeed.Location) note else "") }

        Row(
            Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(start = 28.dp, end = 28.dp, bottom = 40.dp),
            horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically,
        ) {
            val first = pager.currentPage == 0
            Box(
                Modifier.heightIn(min = 44.dp).widthIn(min = 44.dp).clip(RoundedCornerShape(12.dp))
                    .clickable(onClickLabel = if (first) "Skip" else "Back", role = Role.Button) { if (first) onSkip() else go(pager.currentPage - 1) }
                    .then(if (first) Modifier else Modifier.semantics { contentDescription = "Back" }),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (first) Text("Skip", style = HomewardType.Label) else Chevron(forward = false, HomewardColors.Text)
            }
            // A screen that asks for something says so on the button; the others have the plain square arrow.
            val page = pages[pager.currentPage]
            Row(
                Modifier.height(56.dp).then(if (page.ask == null) Modifier.width(56.dp) else Modifier)
                    .graphicsLayer { alpha = if (asking) 0.6f else 1f }
                    .clip(RoundedCornerShape(18.dp)).background(HomewardColors.Primary)
                    .clickable(enabled = !asking, role = Role.Button) {
                        if (page.needs == IntroNeed.Location) {
                            asking = true
                            askLocation.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
                        } else forward()
                    }
                    .then(if (page.ask == null) Modifier.semantics { contentDescription = "Next" } else Modifier.padding(start = 22.dp, end = 16.dp)),
                horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
            ) {
                page.ask?.let { Text(it, style = HomewardType.Label, color = Color.White) }
                Chevron(forward = true, Color.White)
            }
        }
    }
}

// Where the pager is, in screens: 1.5 = halfway between the second and the third.
private val PagerState.position: Float get() = currentPage + currentPageOffsetFraction

// One screen: the picture fills what is left above the headline and the paragraph. The bottom 132dp is kept
// free for the two buttons, which stay in place while the screens move.
@Composable
private fun IntroPageView(page: IntroPage, n: Int, pager: PagerState, still: Boolean, seen: SnapshotStateList<Boolean>, note: String) {
    if (!still) LaunchedEffect(n) { snapshotFlow { IntroPages.inView(n, pager.position) }.first { it }; seen[n] = true }

    Column(Modifier.fillMaxSize().clipToBounds().padding(bottom = 132.dp), verticalArrangement = Arrangement.Bottom) {
        IntroPicture(page.description, page.shape, mirrored = n % 2 == 1, Modifier.weight(1f, fill = false).heightIn(max = 470.dp).fillMaxHeight()) {
            page.layers.forEach { layer ->
                val alpha by animateFloatAsState(if (still || seen[n]) 1f else 0f, tween(IntroPages.FADE_MS, layer.fadeDelayMs, EaseOut), label = "intro layer")
                Image(
                    painterResource(picture(page.art, layer)), contentDescription = null,
                    modifier = Modifier.fillMaxWidth().aspectRatio(INTRO_PICTURE_RATIO).graphicsLayer {
                        this.alpha = alpha
                        if (!still) translationX = IntroPages.slide(layer, n, pager.position, pager.layoutInfo.pageSize.toFloat())
                    },
                )
            }
        }
        Column(Modifier.padding(horizontal = 28.dp)) {
            IntroWords(page.title, page.text)
            // One short line when something she was asked for is off; read out by TalkBack when it appears.
            Box(Modifier.padding(top = 8.dp).semantics { liveRegion = LiveRegionMode.Polite }) {
                if (note.isNotEmpty()) Text(note, style = HomewardType.Small, color = HomewardColors.Text)
            }
        }
    }
}

// SHARED with "Where are you staying?" (StayStep.kt): the picture area, the words and the flat shapes.

internal const val INTRO_PICTURE_RATIO = 960f / 660f // every intro picture is 960 x 660

// The picture area of a tinted screen: the flat shapes, and on top the picture's layers, stacked exactly,
// a little above the bottom of the area. `modifier` says how tall it is.
@Composable
internal fun IntroPicture(description: String, shape: Color, mirrored: Boolean, modifier: Modifier = Modifier, layers: @Composable BoxScope.() -> Unit) {
    BoxWithConstraints(
        modifier.fillMaxWidth().padding(start = 6.dp, end = 6.dp, top = 28.dp)
            .semantics { contentDescription = description; role = Role.Image },
    ) {
        Canvas(Modifier.fillMaxSize()) { introShapes(shape, mirrored) }
        Box(Modifier.fillMaxSize().padding(bottom = maxHeight * 0.08f), contentAlignment = Alignment.BottomCenter, content = layers)
    }
}

private val TitleStyle = HomewardType.Display.copy(fontSize = 32.sp, lineHeight = 38.sp, letterSpacing = (-0.4).sp)
private val TextStyle = HomewardType.Body.copy(fontSize = 15.sp, lineHeight = 22.sp, color = HomewardColors.TextMuted)

// The bold two-line headline and the muted paragraph under it. The swiped screens keep room for three lines
// of text, so the headline sits at the same height on each of them.
@Composable
internal fun IntroWords(title: String, text: String, minLines: Int = 3) {
    Text(title, style = TitleStyle)
    Spacer(Modifier.height(14.dp))
    Text(text, style = TextStyle, minLines = minLines, modifier = Modifier.widthIn(max = 320.dp))
}

// The flat shapes behind a picture: a triangle, a half ring and a circle in the screen's deeper tint, and three
// small dark dots. No gradients, no glow, no shadows. Every second screen has them mirrored.
internal fun DrawScope.introShapes(color: Color, mirrored: Boolean) {
    val w = size.width
    val h = size.height
    fun px(dp: Float) = dp.dp.toPx()

    // Triangle, 64 x 58, pointing down.
    val triangle = Path().apply { moveTo(px(32f), px(58f)); lineTo(0f, 0f); lineTo(px(64f), px(58f) * 0.12f); close() }
    if (mirrored) translate(w * 0.87f - px(64f), h * 0.20f) { rotate(-18f, Offset(px(32f), px(29f))) { drawPath(triangle, color) } }
    else translate(w * 0.86f - px(64f), h * 0.08f) { drawPath(triangle, color) }

    // Half ring: a 192 wide ring, 21 thick, of which the top (or, mirrored, the bottom) half shows.
    val ring = px(192f)
    val ringLeft = if (mirrored) -px(52f) else w + px(34f) - ring
    val ringTop = if (mirrored) h * 0.02f else h * 0.94f - ring
    val cut = ringTop + ring * 0.48f
    clipRect(top = if (mirrored) cut else ringTop, bottom = if (mirrored) ringTop + ring else cut, left = ringLeft, right = ringLeft + ring) {
        drawCircle(color, radius = (ring - px(21f)) / 2, center = Offset(ringLeft + ring / 2, ringTop + ring / 2), style = Stroke(px(21f)))
    }

    // Circle, 96 wide, half off the side of the screen.
    val blobLeft = if (mirrored) w + px(30f) - px(96f) else -px(34f)
    drawCircle(color, radius = px(48f), center = Offset(blobLeft + px(48f), h * 0.84f - px(48f)), alpha = 0.7f)

    // Three small dark dots.
    // On mirrored screens they sit apart from the half ring and the triangle, so nothing bunches in one corner.
    drawCircle(HomewardColors.Text, px(6f), Offset(w * (if (mirrored) 0.46f else 0.16f) + px(6f), h * (if (mirrored) 0.07f else 0.14f) + px(6f)))
    drawCircle(HomewardColors.Text, px(4.5f), Offset(w * (if (mirrored) 0.91f else 0.88f) - px(4.5f), h * (if (mirrored) 0.52f else 0.46f) + px(4.5f)))
    drawCircle(HomewardColors.Text, px(3.5f), Offset(w * (if (mirrored) 0.08f else 0.10f) + px(3.5f), h * (if (mirrored) 0.58f else 0.52f) + px(3.5f)))
}

// The arrow on the two buttons: a 24dp chevron with round ends.
@Composable
private fun Chevron(forward: Boolean, color: Color) {
    Canvas(Modifier.size(24.dp)) {
        val u = size.width / 24f
        val path = Path().apply {
            if (forward) { moveTo(9 * u, 5 * u); lineTo(16 * u, 12 * u); lineTo(9 * u, 19 * u) }
            else { moveTo(15 * u, 5 * u); lineTo(8 * u, 12 * u); lineTo(15 * u, 19 * u) }
        }
        drawPath(path, color, style = Stroke(2.4f * u, cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

// The picture file for one layer of one screen (res/drawable-nodpi).
@DrawableRes
private fun picture(art: String, layer: IntroLayer): Int = when (art to layer) {
    "1_walk" to IntroLayer.Objects -> R.drawable.intro_1_walk_objects
    "1_walk" to IntroLayer.People -> R.drawable.intro_1_walk_people
    "1_walk" to IntroLayer.Traveler -> R.drawable.intro_1_walk_traveler
    "2_nosignal" to IntroLayer.Objects -> R.drawable.intro_2_nosignal_objects
    "2_nosignal" to IntroLayer.People -> R.drawable.intro_2_nosignal_people
    "2_nosignal" to IntroLayer.Traveler -> R.drawable.intro_2_nosignal_traveler
    "3_people" to IntroLayer.Objects -> R.drawable.intro_3_people_objects
    "3_people" to IntroLayer.People -> R.drawable.intro_3_people_people
    "4_sos" to IntroLayer.Objects -> R.drawable.intro_4_sos_objects
    "4_sos" to IntroLayer.People -> R.drawable.intro_4_sos_people
    "4_sos" to IntroLayer.Traveler -> R.drawable.intro_4_sos_traveler
    else -> error("No intro picture $art / $layer")
}
