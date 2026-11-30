package app.homeward.features.onboarding

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.LocalHospital
import androidx.compose.material.icons.outlined.LocalPolice
import androidx.compose.material.icons.outlined.Memory
import androidx.compose.material.icons.outlined.WarningAmber
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import app.homeward.R
import app.homeward.ai.OnDeviceModelSetup
import app.homeward.app.AppServices
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.IconCircle
import app.homeward.design.components.PrimaryButton
import app.homeward.device.GeoPoint
import app.homeward.features.home.NearbyFeed
import app.homeward.features.nearhelp.NearHelp
import app.homeward.features.safetypack.PackUpdater
import app.homeward.features.safetypack.SafePlace
import app.homeward.features.safetypack.SafetyPack
import app.homeward.features.safetypack.ZoneLevel
import kotlinx.coroutines.launch

// "Getting <city> ready" (the website's web/live/js/onboard.js, ready()): the amber picture screen with the city
// picture and one white outlined box of rows that tick off as things are saved: hospitals, police, areas to avoid
// at night and the AI for the phone. While on wifi it gets the pack (cloud AI, only in a city Beacon has no pack
// for), real places to get help (OpenStreetMap) and the on-device model. The button works any time; the rest
// keeps going in the background.
// Far from the saved pack's city (and no new pack could be made), it says "your city" and counts only the real
// places found around her (nearhelp/): nothing from another city is shown as hers.
@Composable
fun GetReadyStep(onDone: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var pack by remember { mutableStateOf<SafetyPack?>(null) } // null until the pack is checked/updated
    var nearby by remember { mutableStateOf<List<SafePlace>?>(null) } // far from the pack's city: the places around her
    var aiLine by remember { mutableStateOf("Checking this phone") }
    var aiDone by remember { mutableStateOf(false) }
    val first = remember { AppServices.packStore.load() }
    val here = remember { AppServices.location.lastKnown() }

    LaunchedEffect(Unit) {
        scope.launch {
            OnDeviceModelSetup.ensureDownloaded { state ->
                aiDone = state != OnDeviceModelSetup.State.Downloading
                aiLine = when (state) {
                    OnDeviceModelSetup.State.Ready -> "Runs offline on this phone"
                    OnDeviceModelSetup.State.Downloading -> "Downloading"
                    OnDeviceModelSetup.State.NotSupported -> "This phone uses cloud AI instead"
                }
            }
        }
        PackUpdater.updateIfNeeded(context)
        val saved = AppServices.packStore.load()
        if (here != null && NearHelp.farFromPack(here, saved)) nearby = AppServices.nearby.around(here)
        pack = saved
    }

    val p = pack
    val shown = p ?: first
    val far = here != null && NearHelp.farFromPack(here, shown)
    val city = if (far) "" else shown.city
    val places = if (far) nearby.orEmpty() else shown.safePlaces
    val done = p != null
    val hospitals = places.filter { it.kind == "hospital" }
    val stations = places.filter { it.kind == "police" }
    val areas = if (far) emptyList() else shown.zones.filter { it.level != ZoneLevel.Safer }
    fun nearest(list: List<SafePlace>) = here?.let { h -> list.minByOrNull { h.metersTo(GeoPoint(it.lat, it.lng)) } }
        ?.let { "Nearest: ${it.name}, ${NearbyFeed.placeDistance(here.metersTo(GeoPoint(it.lat, it.lng)).toInt())}" }
    // "0 hospitals" reads like a bug: say plainly that none was found.
    // Far from the pack's city with no connection, Beacon hasn't looked yet: it says so, and that row keeps turning.
    val notLooked = far && places.isEmpty() && remember(done) { !AppServices.network.hasInternet() }
    val found = done && !notLooked
    fun count(n: Int, one: String, many: String, none: String) = when { n > 0 -> "$n ${if (n == 1) one else many}"; found -> none; else -> many.replaceFirstChar { it.uppercase() } }
    val needsConnection = "Beacon needs a connection once to find them."
    val ambulance = NearHelp.ambulance(far, shown, AppServices.nearby.countryCode())
    val police = NearHelp.police(far, shown, AppServices.nearby.countryCode())

    PictureStep(
        HomewardColors.AmberTint, HomewardColors.AmberShape, "The traveler walks down a street with a hospital, a police station and a home, and a signpost pointing to each.", scrolls = true,
        picture = { Image(painterResource(R.drawable.intro_7_city), contentDescription = null, modifier = Modifier.fillMaxWidth().aspectRatio(INTRO_PICTURE_RATIO)) },
    ) {
        IntroWords("Getting\n${city.ifBlank { "your city" }} ready")
        Spacer(Modifier.height(20.dp))
        Column(Modifier.semantics { liveRegion = LiveRegionMode.Polite }) {
            RowsBox {
                ReadyRow(Icons.Outlined.LocalHospital, HomewardColors.Red, HomewardColors.RedTint, count(hospitals.size, "hospital", "hospitals", "No hospital found nearby"), if (notLooked) "${ambulance.label}. $needsConnection" else nearest(hospitals) ?: ambulance.label, found)
                RowLine()
                ReadyRow(Icons.Outlined.LocalPolice, HomewardColors.Primary, HomewardColors.PrimaryTint, count(stations.size, "police station", "police stations", "No police station found nearby"), if (notLooked) "${police.label}. $needsConnection" else nearest(stations) ?: police.label, found)
                RowLine()
                ReadyRow(Icons.Outlined.WarningAmber, HomewardColors.Red, HomewardColors.RedTint,
                    if (!done || areas.isEmpty()) "Areas to avoid at night" else "${areas.size} ${if (areas.size == 1) "area" else "areas"} to avoid at night",
                    when { !done -> "Checking the city"; areas.isEmpty() -> "None saved for here yet"; else -> areas.joinToString(", ") { it.name } }, done)
                RowLine()
                ReadyRow(Icons.Outlined.Memory, HomewardColors.Green, HomewardColors.GreenTint, "AI for your phone", aiLine, aiDone)
            }
        }
        Spacer(Modifier.height(10.dp))
        PrimaryButton("Start exploring${if (city.isBlank()) "" else " $city"}", onClick = onDone)
    }
}

// One row: icon tile, what it is, and at the end a blue ring that turns while it is being saved, then a green tick.
@Composable
private fun ReadyRow(icon: ImageVector, tint: Color, tile: Color, title: String, detail: String, done: Boolean) {
    Row(Modifier.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        IconCircle(icon, size = 36, tint = tint, background = tile)
        Column(Modifier.weight(1f)) { Text(title, style = HomewardType.Label); Text(detail, style = HomewardType.Small, maxLines = 2) }
        if (done) Box(Modifier.size(20.dp).background(HomewardColors.Green, CircleShape).semantics { contentDescription = "Done" }, contentAlignment = Alignment.Center) {
            Icon(Icons.Outlined.Check, null, tint = Color.White, modifier = Modifier.size(14.dp))
        } else {
            val turn by rememberInfiniteTransition(label = "ready").animateFloat(0f, 360f, infiniteRepeatable(tween(800, easing = LinearEasing)), label = "turn")
            Canvas(Modifier.size(20.dp).semantics { contentDescription = "Working on it" }) {
                drawArc(HomewardColors.Primary, startAngle = turn, sweepAngle = 270f, useCenter = false, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round))
            }
        }
    }
}
