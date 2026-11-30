package app.homeward.features.home

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import app.homeward.design.HomewardColors
import app.homeward.design.components.pictureBox
import app.homeward.app.AppServices
import app.homeward.design.HomewardType
import app.homeward.design.components.rememberBlinkOn
import app.homeward.features.scancheck.RecommendedPlace
import app.homeward.device.GeoPoint
import app.homeward.features.checkin.CheckInSender
import app.homeward.features.cityareas.CityAreaLookup
import app.homeward.features.cityareas.CityAreas
import app.homeward.features.cityareas.CityLookCard
import app.homeward.features.incident.contracts.IncidentPhase
import app.homeward.features.lapamap.Heading
import app.homeward.features.lapamap.LapaBadges
import app.homeward.features.lapamap.LapaIllustratedMap
import app.homeward.features.lapamap.LapaMapProjection
import app.homeward.features.offlinemap.MapStyle
import app.homeward.features.policecall.PoliceCaller
import app.homeward.features.safeplace.SafePlacePicker
import app.homeward.features.safetymap.ApproachDetector
import app.homeward.features.safetymap.SafetyMapView
import app.homeward.features.safetymap.ZoneChecker
import app.homeward.features.safetymap.ZoneWarningWriter
import app.homeward.features.safetypack.ZoneLevel
import app.homeward.features.stay.StayPlaces
import app.homeward.features.walkroute.WalkToCard
import app.homeward.features.walkroute.WalkToFinder
import kotlinx.coroutines.launch
import java.util.Calendar

// Home is the map, calm like a maps app: the map fills the screen, one "Ask Beacon anything" bar floats on top and
// one bar at the bottom (Help, People, SOS, Scan, More). Everything else opens in a card over the bottom bar only
// when asked for. The map follows you live; a red-zone alert shows under the Ask bar (plus a buzz) when you walk toward one.
// Inside Lapa the map is the illustrated one (lapamap/); anywhere else it is the real street map (safetymap/).
// `highlightName` is a place Beacon recommended (Ask Beacon or a scan): it blinks yellow on the map until you tap the map.
// `lookCity` is another city Ask Beacon looked up (cityareas/): the map opens there with its areas to avoid in red,
// with a card over the bottom bar with "Back to you". Everything else on Home stays about where you are.
// `showWalk` = Ask Beacon just worked out the walk to a place she typed (walkroute/): the map shows that route,
// with a card over the bottom bar with "Close". It is only shown, never saved.
// The place she is staying (stay/, typed in onboarding) is a small blue home pin on the real street map.
// This file only wires the pieces together.
@Composable
fun HomeScreen(onSos: () -> Unit, onEditContacts: () -> Unit, onAsk: (String) -> Unit, onScan: () -> Unit, highlightName: String = "", lookCity: String = "", showWalk: Boolean = false) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val pack = remember { AppServices.packStore.load() }
    val stay = remember { AppServices.stay.load() } // the place she is staying, if she saved one in onboarding
    val incident by AppServices.incident.view.collectAsState()
    // Your position: starts at the last known fix, then follows GPS live while Home is open.
    var here by remember { mutableStateOf(AppServices.location.lastKnown() ?: GeoPoint(pack.zones.first().polygon[0][0], pack.zones.first().polygon[0][1])) }
    // Does Beacon know where she is yet? Until it does, a quiet line under the Ask bar says so.
    var located by remember { mutableStateOf(AppServices.location.lastKnown() != null) }
    val locationAllowed = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
        ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
    val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
    val redZone = remember(here) { ZoneChecker.redZoneAhead(here, pack.zones, hour) }
    val safePlace = remember(here) { SafePlacePicker.pick(here, pack.safePlaces, hour) }

    // The recommended place: a yellow ring that blinks for 8 seconds, then stays until you tap the map.
    val recommended = remember(highlightName) { RecommendedPlace.byName(highlightName, pack) }
    var showRecommended by remember(recommended) { mutableStateOf(recommended != null) }
    val shown = recommended?.takeIf { showRecommended }
    // On the drawn map: its badge if it has one (police, hospital), else its GPS spot on the drawing.
    val shownSpot = shown?.let { LapaBadges.spotFor(it) ?: LapaMapProjection.toSpot(GeoPoint(it.lat, it.lng)) }
    val ringOn = rememberBlinkOn(shown)
    val sheetPlace = shown?.let {
        val m = here.metersTo(GeoPoint(it.lat, it.lng)).toInt()
        SafePlacePicker.Pick(it, m, "${it.name}, $m m. Beacon recommended it.")
    } ?: safePlace

    // Walking toward a red zone? Buzz once (ApproachDetector decides when) and the banner shows.
    val detector = remember { ApproachDetector() }
    var heading by remember { mutableStateOf<Float?>(null) } // which way you're walking; null until you move
    LaunchedEffect(Unit) {
        AppServices.locationUpdates.stream().collect { point ->
            Heading.between(here, point)?.let { heading = it }
            here = point; located = true
            val nowHour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
            if (detector.update(point, pack.zones, nowHour, System.currentTimeMillis()) != null) AppServices.haptics.warn()
        }
    }
    var showSafePlace by remember { mutableStateOf(false) }
    var popup by remember { mutableStateOf<String?>(null) }
    var drawer by remember { mutableStateOf(HomeDrawer.None) } // Help or More, open over the bottom bar
    var topPx by remember { mutableStateOf(0) }    // measured: the Ask bar and what is under it
    var dockPx by remember { mutableStateOf(0) }   // measured: the bottom bar with whatever is open over it
    var restPx by remember { mutableStateOf(0) }   // the same with Help and More closed: what the map keeps clear of
    var look by remember(lookCity) { mutableStateOf(CityAreaLookup.saved(lookCity)) } // null = the normal Home
    val lookZones = remember(look) { look?.let { CityAreas.zones(it) }.orEmpty() }
    var walk by remember(showWalk) { mutableStateOf(if (showWalk) WalkToFinder.last else null) } // null = the normal Home
    // The place the map is pointing at (Beacon recommended it, or she tapped it in Help): its card sits over the bar.
    val pointed = shown?.let { sheetPlace } ?: safePlace?.takeIf { showSafePlace }
    BackHandler(drawer != HomeDrawer.None) { drawer = HomeDrawer.None }

    Box(Modifier.fillMaxSize()) {
        val dismiss = Modifier.pointerInput(shown) { detectTapGestures { showRecommended = false } }
        val looking = look
        val walking = walk
        if (looking != null) {
            // Another city: its areas in red, the map fitted around them (or on its center when there are none).
            SafetyMapView(looking.city.at, lookZones, Modifier.fillMaxSize(), you = here, bottomCoveredPx = restPx, topCoveredPx = topPx,
                fit = lookZones.flatMap { z -> z.polygon.map { GeoPoint(it[0], it[1]) } }.ifEmpty { listOf(looking.city.at) },
                onZoneTap = { zone -> looking.areas.firstOrNull { it.name == zone.name }?.let { popup = CityAreas.about(it) } },
                stay = stay?.at, stayLabel = stay?.let { StayPlaces.pinLabel(it) }.orEmpty())
        }
        // The walk to a place she typed: the whole route in view, on the real street map with the pack's zones.
        else if (walking != null) {
            SafetyMapView(walking.route.path[walking.route.path.size / 2], pack.zones, Modifier.fillMaxSize(), you = here, bottomCoveredPx = restPx, topCoveredPx = topPx,
                fit = walking.route.path, fitMaxZoom = 17.0, route = walking.route.path, shortest = walking.fastest?.path?.takeIf { walking.showShortest },
                destination = walking.to.at, destinationLabel = walking.to.name,
                stay = stay?.at, stayLabel = stay?.let { StayPlaces.pinLabel(it) }.orEmpty())
        }
        // Drawn Lapa map when you're in Lapa, unless the recommended place is outside the drawing.
        else if (LapaMapProjection.contains(here) && (shown == null || shownSpot != null)) {
            // "Red zone / after 11pm": the hour comes from the saved pack.
            val avoid = pack.zones.firstOrNull { it.level == ZoneLevel.Avoid }
            LapaIllustratedMap(LapaMapProjection.toSpot(here), heading, "Red zone" + (avoid?.let { "\nafter ${NearbyFeed.clock(it.riskyFromHour)}" } ?: ""),
                Modifier.fillMaxSize().then(dismiss), highlight = shownSpot)
        } else {
            val center = shown?.let { GeoPoint((here.lat + it.lat) / 2, (here.lng + it.lng) / 2) } ?: here
            SafetyMapView(center, pack.zones, Modifier.fillMaxSize(), you = here, highlight = shown ?: if (showSafePlace) safePlace?.place else null,
                bottomCoveredPx = restPx, topCoveredPx = topPx, highlightRing = shown != null && ringOn,
                stay = stay?.at, stayLabel = stay?.let { StayPlaces.pinLabel(it) }.orEmpty())
        }

        // Map credit, required by the OpenStreetMap license (map tiles and safe places). Sits just above the bar.
        Text(
            MapStyle.credit, style = HomewardType.PlaceLabel,
            modifier = Modifier.align(Alignment.BottomEnd)
                .padding(bottom = with(LocalDensity.current) { dockPx.toDp() } + 6.dp, end = 16.dp),
        )

        // Top: the Ask bar, and under it only what matters right now.
        Column(Modifier.onSizeChanged { topPx = it.height }.statusBarsPadding().padding(start = 16.dp, end = 16.dp, top = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            HomeAskBar(onAsk = { onAsk("") })
            redZone?.let { zone ->
                RedZoneBanner(zone, ZoneChecker.distanceToZone(here, zone).toInt(), onClick = {
                    scope.launch {
                        showSafePlace = true; drawer = HomeDrawer.None
                        popup = ZoneWarningWriter.write(zone) + "\n\n" + zone.reasons.joinToString("\n") { "• $it" } +
                            (safePlace?.let { "\n\nGo to: ${it.reason}" } ?: "")
                    }
                })
            }
            HomeText.locationHint(locationAllowed, located)?.let { HomeHint(it) }
        }

        // Bottom: the bar, and over it one card at a time: Help, More, or what the map is showing.
        Column(
            Modifier.align(Alignment.BottomCenter).onSizeChanged { dockPx = it.height; if (drawer == HomeDrawer.None) restPx = it.height }
                .navigationBarsPadding().padding(start = 16.dp, end = 16.dp, bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            when (drawer) {
                HomeDrawer.Help -> HomeDrawerBox("Help near you", onClose = { drawer = HomeDrawer.None }) {
                    HelpDrawer(
                        police = pack.police, place = sheetPlace,
                        onPlace = { showSafePlace = true; drawer = HomeDrawer.None; popup = sheetPlace?.reason ?: "No open safe place saved nearby." },
                        onImOk = {
                            scope.launch {
                                val reached = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { CheckInSender.send() }
                                popup = if (reached.isEmpty()) "Add someone first (People)." else "Sent \"I'm OK\" to ${reached.joinToString(", ")}."
                            }
                        },
                        onPolice = { PoliceCaller.dial(context, pack.police) },
                    )
                }
                HomeDrawer.More -> HomeDrawerBox("More", onClose = { drawer = HomeDrawer.None }) { MoreDrawer(onContacts = onEditContacts) }
                HomeDrawer.None -> when {
                    looking != null -> HomeDrawerBox(null, onClose = {}) { CityLookCard(looking, onBack = { look = null }) }
                    walking != null -> HomeDrawerBox(null, onClose = {}) { WalkToCard(walking, onClose = { walk = null }) }
                    pointed != null -> HomeDrawerBox(null, onClose = {}) {
                        PlaceCard(pointed, Modifier.pictureBox(RoundedCornerShape(22.dp))) {
                            Text("Close", style = HomewardType.Label, color = HomewardColors.Primary,
                                modifier = Modifier.clickable { showRecommended = false; showSafePlace = false }.padding(horizontal = 8.dp, vertical = 12.dp))
                        }
                    }
                }
            }
            HomeBar(
                open = drawer, sosActive = incident.phase == IncidentPhase.SosActive,
                onHelp = { drawer = drawer.tap(HomeDrawer.Help) },
                onPeople = onEditContacts,
                onSos = onSos,
                onScan = onScan,
                onMore = { drawer = drawer.tap(HomeDrawer.More) },
            )
        }
    }

    popup?.let { AlertDialog(onDismissRequest = { popup = null }, confirmButton = { TextButton({ popup = null }) { Text("OK") } }, text = { Text(it) }) }
}
