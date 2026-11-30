package app.homeward.features.ask

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.animation.core.EaseInOut
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import app.homeward.design.components.Chip
import app.homeward.design.components.pictureBox
import app.homeward.features.home.BeaconMark
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.app.AppServices
import app.homeward.device.GeoPoint
import app.homeward.device.Speaker
import app.homeward.features.cityareas.CityAreaLookup
import app.homeward.features.cityareas.CityAreas
import app.homeward.features.scancheck.RecommendedPlace
import app.homeward.features.walkroute.FoundPlace
import app.homeward.features.walkroute.WalkTo
import app.homeward.features.walkroute.WalkToFinder
import java.util.Calendar
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// One line of the chat. `fromYou` = the traveler's question; otherwise Beacon's answer.
// `place` is the saved place Beacon recommended in this answer (picked in code), for "Show on map".
// `city` is another city whose areas to avoid Beacon just looked up (cityareas/), for "Show … on the map".
private data class ChatLine(val fromYou: Boolean, val text: String, val place: String? = null, val city: String? = null)

// Chat with Beacon, as on the website: Beacon's lighthouse at the top (it fades gently while Beacon is thinking),
// your questions in blue on the right, Beacon's answers in white on the left, all outlined, and a box to type the
// next one. It keeps the last answers in mind for follow-ups. Tap the lighthouse to hear the last answer read out
// loud (the phone's own voice, works offline).
// `firstQuestion` is what was tapped on Home ("" opens an empty chat). `onShowPlace` opens Home with that place blinking yellow.
// `onShowCity` opens Home with the map on another city and its areas to avoid.
// A place or an address typed here works as in a maps app: Beacon finds it near her, works out the walk around the
// red areas (walkroute/) and `onShowWalk` opens Home with that route on the map.
@Composable
fun AskBeaconScreen(firstQuestion: String, onBack: () -> Unit, onShowPlace: (String) -> Unit, onShowCity: (String) -> Unit, onShowWalk: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val lines = remember { mutableStateListOf<ChatLine>() }
    var typed by rememberSaveable { mutableStateOf("") }
    var thinking by remember { mutableStateOf(false) }
    var lookingUp by remember { mutableStateOf<String?>(null) } // the line shown while another city or a place is looked up
    var shownChars by remember { mutableIntStateOf(0) }   // the newest answer types itself out
    var speaking by remember { mutableStateOf(false) }
    val speaker = remember { Speaker(context) }
    DisposableEffect(Unit) { onDispose { speaker.release() } }
    val list = rememberLazyListState()

    fun ask(q: String) {
        if (q.isBlank() || thinking) return
        // The earlier question/answer pairs, so follow-ups make sense.
        val earlier = lines.chunked(2).filter { it.size == 2 }.map { it[0].text to it[1].text }
        lines += ChatLine(fromYou = true, text = q.trim()); typed = ""; thinking = true
        scope.launch {
            val text = q.trim()
            suspend fun say(reply: String, place: String? = null) {
                lookingUp = null; thinking = false
                lines += ChatLine(fromYou = false, text = reply, place = place)
                shownChars = 0
                while (shownChars < reply.length) { delay(18); shownChars = (shownChars + 2).coerceAtMost(reply.length) }
            }
            // An address or "directions to X": the walk from here, around the red areas, on the map. True = answered.
            // quiet: the words only might be a place ("Navy Pier"); if they aren't one nearby, say nothing and go on.
            suspend fun goTo(dest: String, quiet: Boolean): Boolean {
                suspend fun sayNo(reply: String): Boolean { if (!quiet) say(reply); return !quiet }
                val here = AppServices.location.lastKnown() ?: return sayNo(WalkTo.NO_LOCATION)
                // Offline, only the saved places have names. That's a hint, so a name that isn't saved is still looked up.
                val online = AppServices.network.hasInternet()
                if (!quiet) lookingUp = WalkTo.finding(dest)
                val pack = AppServices.packStore.load()
                fun saved() = WalkTo.savedMatch(dest, listOfNotNull(AppServices.stay.place.value?.let { FoundPlace(it.name, it.at) }) +
                    AppServices.packHere().safePlaces.map { FoundPlace(it.name, GeoPoint(it.lat, it.lng)) })
                var place = if (online) null else saved()
                if (place == null && (online || !quiet)) place = WalkToFinder.place(dest, here, pack.city, quiet)
                if (place == null && online && !quiet) place = saved() // connected, but the lookup didn't answer
                val found = place ?: return sayNo(if (online) WalkTo.notFound(dest) else WalkTo.OFFLINE)
                val far = here.metersTo(found.at).toInt()
                if (far > WalkTo.MAX_WALK_M) return sayNo(WalkTo.tooFar(found, far))
                lookingUp = WalkTo.workingOut(found)
                WalkToFinder.route(here, found, pack)?.let { say(it); return true }
                onShowWalk() // straight to the map, as a maps app does
                return true
            }
            Destination.from(text)?.let { goTo(it, quiet = false); return@launch }
            // A few words that aren't a question about safety: try them as a place nearby first.
            val mightBePlace = Destination.mightBePlace(text)
            if (mightBePlace && goTo(Destination.bare(text), quiet = true)) return@launch
            // "Show me the dangerous areas in Lisbon" (before booking a hotel there): look that city up and offer its map.
            // If the lookup can't run, the question is answered as usual below.
            val look = CityAreaLookup.cityFor(q.trim())?.let { city ->
                lookingUp = CityAreas.looking(city)
                CityAreaLookup.look(city).also { lookingUp = null }
            }
            if (look != null) {
                val text = CityAreas.answer(look)
                thinking = false
                lines += ChatLine(fromYou = false, text = text, city = look.city.name)
                shownChars = 0
                while (shownChars < text.length) { delay(18); shownChars = (shownChars + 2).coerceAtMost(text.length) }
                return@launch
            }
            val answer = AskBeacon.answer(q.trim(), earlier)
            // Nothing to say about it: before giving up, see if it is a place she wants to walk to.
            if (!mightBePlace && Regex("don'?t have that saved", RegexOption.IGNORE_CASE).containsMatchIn(answer.text) && goTo(Destination.bare(text), quiet = true)) return@launch
            val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
            val place = RecommendedPlace.pick(q.trim(), AppServices.packHere(), AppServices.location.lastKnown(), hour)?.name
            say(answer.text, place)
        }
    }
    LaunchedEffect(Unit) { if (firstQuestion.isNotBlank()) ask(firstQuestion) }
    LaunchedEffect(lines.size, thinking) { if (lines.isNotEmpty()) list.animateScrollToItem(lines.size - 1) }

    val lastAnswer = lines.lastOrNull { !it.fromYou }?.text
    val typing = lastAnswer != null && !lines.last().fromYou && shownChars < lastAnswer.length
    // While Beacon is thinking its lighthouse fades to 45% and back, once a second (still if animations are off).
    val fade by rememberInfiniteTransition(label = "thinking").animateFloat(1f, 0.45f, infiniteRepeatable(tween(500, easing = EaseInOut), RepeatMode.Reverse), label = "fade")

    Column(Modifier.fillMaxSize().background(HomewardColors.Background).systemBarsPadding().imePadding().padding(horizontal = 20.dp, vertical = 12.dp)) {
        Box(Modifier.fillMaxWidth()) {
            Icon(Icons.AutoMirrored.Outlined.ArrowBack, "Back", tint = HomewardColors.Text,
                modifier = Modifier.align(Alignment.CenterStart).offset(x = (-10).dp).clip(RoundedCornerShape(50)).clickable(role = Role.Button, onClick = onBack).padding(10.dp).size(24.dp))
            BeaconMark(48, Modifier.align(Alignment.Center).graphicsLayer { alpha = if (thinking) fade else 1f }
                .clip(RoundedCornerShape(14.dp))
                .clickable(enabled = lastAnswer != null, onClickLabel = if (speaking) "Stop reading" else "Read the last answer out loud") {
                    if (speaking) speaker.stop() else lastAnswer?.let { speaker.speak(it) { on -> speaking = on } }
                }
                .semantics { contentDescription = "Beacon" })
        }

        LazyColumn(Modifier.weight(1f).fillMaxWidth(), state = list, verticalArrangement = Arrangement.spacedBy(12.dp), contentPadding = PaddingValues(vertical = 16.dp)) {
            itemsIndexed(lines) { i, line ->
                val newest = i == lines.lastIndex && !line.fromYou
                Bubble(line.fromYou, if (newest) line.text.take(shownChars) else line.text)
                val doneTyping = !newest || shownChars >= line.text.length
                // Under an answer: "Show … on the map" when it names a place.
                if (!line.fromYou && doneTyping && (line.city != null || line.place != null)) Row(Modifier.padding(top = 6.dp, start = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    if (line.city != null) Text("Show ${line.city} on the map", style = HomewardType.Label, color = HomewardColors.Primary,
                        modifier = Modifier.clickable { onShowCity(line.city) }.padding(vertical = 6.dp))
                    if (line.place != null) {
                        Text("Show ${line.place} on the map", style = HomewardType.Label, color = HomewardColors.Primary,
                            modifier = Modifier.clickable { onShowPlace(line.place) }.padding(vertical = 6.dp))
                    }
                }
            }
            if (thinking) item { Bubble(fromYou = false, text = lookingUp ?: "…") }
            // Ready-made questions before the first one
            if (lines.isEmpty() && !thinking) item {
                Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    listOf("Is this area OK now?", "Where can I get help?", "I think I'm being followed", "What's the emergency number?").forEach { q -> Chip(q) { ask(q) } }
                }
            }
        }

        Row(Modifier.fillMaxWidth().pictureBox(RoundedCornerShape(22.dp), step = true).padding(start = 16.dp, end = 6.dp, top = 6.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) {
                if (typed.isEmpty()) Text("Ask Beacon anything", style = HomewardType.Body, color = HomewardColors.TextMuted, maxLines = 1)
                BasicTextField(
                    typed, { typed = it }, textStyle = HomewardType.Body, singleLine = true, cursorBrush = SolidColor(HomewardColors.Primary),
                    modifier = Modifier.fillMaxWidth().semantics { contentDescription = "Your question" },
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send), keyboardActions = KeyboardActions(onSend = { ask(typed) }),
                )
            }
            val square = RoundedCornerShape(15.dp)
            Box(Modifier.size(44.dp).clip(square).background(HomewardColors.Primary).border(2.dp, HomewardColors.Text, square).clickable(role = Role.Button) { ask(typed) }, contentAlignment = Alignment.Center) {
                Icon(Icons.AutoMirrored.Outlined.ArrowForward, "Send", tint = Color.White)
            }
        }
    }
}

// Your questions: blue, on the right. Beacon's answers: white, on the left. Both with the dark outline.
@Composable
private fun Bubble(fromYou: Boolean, text: String) {
    Box(Modifier.fillMaxWidth(), contentAlignment = if (fromYou) Alignment.CenterEnd else Alignment.CenterStart) {
        Text(
            text, style = if (fromYou) HomewardType.Label else HomewardType.Body, color = if (fromYou) Color.White else HomewardColors.Text,
            modifier = Modifier.widthIn(max = 300.dp)
                .pictureBox(if (fromYou) RoundedCornerShape(20.dp, 20.dp, 6.dp, 20.dp) else RoundedCornerShape(20.dp, 20.dp, 20.dp, 6.dp), if (fromYou) HomewardColors.Primary else HomewardColors.Surface)
                .padding(horizontal = 16.dp, vertical = 12.dp),
        )
    }
}
