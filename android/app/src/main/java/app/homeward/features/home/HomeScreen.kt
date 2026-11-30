package app.homeward.features.home

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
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
import app.homeward.features.nearhelp.NearHelp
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
import app.homeward.features.walkroute.FoundPlace
import app.homeward.features.walkroute.TapPlace
import app.homeward.features.walkroute.WalkTo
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
// A tap on a named place on the street map (a shop, a restaurant, a station: walkroute/TapPlace), or "Walk there" on
// the card of a place to get help, works out the same walk right here.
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
    // The areas to avoid in her city (researchAreas, saved per city) on top of the saved pack's.
    var hereZones by remember { mutableStateOf(AppServices.hereAreas.zonesNear(AppServices.location.lastKnown())) }
    // Only areas within 20 km of her: far-off ones aren't near her (and osmdroid draws them as stray triangles).
    val zones = pack.zones.filter { z -> !located || z.polygon.any { here.metersTo(GeoPoint(it[0], it[1])) < 20_000 } } + hereZones
    LaunchedEffect(located, (here.lat * 20).toInt(), (here.lng * 20).toInt()) {
        if (located) { AppServices.hereAreas.refresh(here); hereZones = AppServices.hereAreas.zonesNear(here) }
        stay?.let { AppServices.hereAreas.refresh(it.at); hereZones = AppServices.hereAreas.zonesNear(here) }
    }
    val redZone = remember(here, hereZones) { ZoneChecker.redZoneAhead(here, zones, hour) }
    // Far from the pack's city (a Rio pack, the phone in Chicago), nothing in the pack is "near her" (nearhelp/):
    // the places to get help are the real ones around her (OpenStreetMap, found once online and kept), or none,
    // and the numbers are her country's when the phone knows it without the network.
    val far = remember(here, located) { located && NearHelp.farFromPack(here, pack) }
    var nearby by remember { mutableStateOf(AppServices.nearby.saved(here)) }
    LaunchedEffect(far, (here.lat * 100).toInt(), (here.lng * 100).toInt()) {
        // Asked again every half minute while there is nothing (no connection yet, or the map servers were busy).
        while (far) { nearby = AppServices.nearby.around(here); if (nearby.isNotEmpty()) break; kotlinx.coroutines.delay(30_000) }
    }
    val places = if (far) nearby else pack.safePlaces
    val country = remember { AppServices.nearby.countryCode() }
    val police = NearHelp.police(far, pack, country)
    val ambulance = NearHelp.ambulance(far, pack, country)
    val safePlace = remember(here, places) { SafePlacePicker.pick(here, places, hour) }

    // The recommended place: a yellow ring that blinks for 8 seconds, then stays until you tap the map.
    val recommended = remember(highlightName, places) { RecommendedPlace.byName(highlightName, pack.copy(safePlaces = places)) }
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
            if (detector.update(point, pack.zones + hereZones, nowHour, System.currentTimeMillis()) != null) AppServices.haptics.warn()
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
    // A walk Home works out itself, one at a time: taps are ignored until it is done.
    var seeking by remember { mutableStateOf(false) }
    var workingOut by remember { mutableStateOf<String?>(null) } // "Working out the way to …", in a card over the bar
    // `loud` = she asked for a walk ("Walk there"): say why when it can't start. A tap on the map may be on nothing, so it stays quiet.
    fun walkThere(loud: Boolean, find: suspend () -> FoundPlace?) {
        if (seeking) return
        if (!located) { if (loud) popup = WalkTo.NO_LOCATION; return }
        if (!AppServices.network.hasInternet()) { if (loud) popup = WalkTo.NO_CONNECTION; return }
        seeking = true
        scope.launch {
            try {
                val place = find() ?: return@launch // nothing named there: nothing happens
                workingOut = WalkTo.workingOut(place)
                val sorry = WalkToFinder.walkTo(here, place, pack)
                if (sorry != null) popup = sorry else { showRecommended = false; showSafePlace = false; walk = WalkToFinder.last }
            } finally { workingOut = null; seeking = false }
        }
    }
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
            SafetyMapView(walking.route.path[walking.route.path.size / 2], zones, Modifier.fillMaxSize(), you = here, bottomCoveredPx = restPx, topCoveredPx = topPx,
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
            SafetyMapView(center, zones, Modifier.fillMaxSize(), you = here, highlight = shown ?: if (showSafePlace) safePlace?.place else null,
                bottomCoveredPx = restPx, topCoveredPx = topPx, highlightRing = shown != null && ringOn,
                stay = stay?.at, stayLabel = stay?.let { StayPlaces.pinLabel(it) }.orEmpty(),
                // A tap on a place drawn on the map: the walk to it. Not zoomed out, not with a card or drawer open,
                // and not inside an area to avoid.
                onMapTap = { at, zoom ->
                    if (drawer == HomeDrawer.None && pointed == null && TapPlace.readable(zoom) &&
                        zones.none { it.level == ZoneLevel.Avoid && ZoneChecker.isInside(at, it.polygon) }
                    ) walkThere(loud = false) { WalkToFinder.placeAt(at) }
                })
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
                        police = police.label, place = sheetPlace,
                        onPlace = { showSafePlace = true; drawer = HomeDrawer.None; popup = sheetPlace?.reason },
                        onImOk = {
                            scope.launch {
                                val reached = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { CheckInSender.send() }
                                popup = if (reached.isEmpty()) "Add someone first (People)." else "Sent \"I'm OK\" to ${reached.joinToString(", ")}."
                            }
                        },
                        onPolice = { PoliceCaller.dial(context, police.number) },
                    )
                }
                HomeDrawer.More -> HomeDrawerBox("More", onClose = { drawer = HomeDrawer.None }) {
                    val embassy = pack.embassyName.takeIf { !far && it.isNotBlank() && pack.embassyPhone.isNotBlank() }
                    MoreDrawer(
                        ambulance = ambulance.label, onAmbulance = { PoliceCaller.dial(context, ambulance.number) },
                        embassy = embassy, onEmbassy = { PoliceCaller.dial(context, pack.embassyPhone) },
                        phrases = !far && pack.localPhrases.isNotEmpty(),
                        onPhrases = { popup = pack.localPhrases.joinToString("\n\n") { "${it.local}\n${it.english}" } },
                    )
                }
                HomeDrawer.None -> when {
                    workingOut != null -> HomeDrawerBox(null, onClose = {}) {
                        Text(workingOut.orEmpty(), style = HomewardType.Small, color = HomewardColors.Text,
                            modifier = Modifier.fillMaxWidth().pictureBox(RoundedCornerShape(22.dp)).padding(14.dp))
                    }
                    looking != null -> HomeDrawerBox(null, onClose = {}) { CityLookCard(looking, onBack = { look = null }) }
                    walking != null -> HomeDrawerBox(null, onClose = {}) { WalkToCard(walking, onClose = { walk = null }) }
                    pointed != null -> HomeDrawerBox(null, onClose = {}) {
                        PlaceCard(pointed, Modifier.pictureBox(RoundedCornerShape(22.dp))) {
                            Column(horizontalAlignment = Alignment.End) {
                                Text("Walk there", style = HomewardType.Label, color = HomewardColors.Primary,
                                    modifier = Modifier.clickable { walkThere(loud = true) { FoundPlace(pointed.place.name, GeoPoint(pointed.place.lat, pointed.place.lng)) } }.padding(horizontal = 8.dp, vertical = 8.dp))
                                Text("Close", style = HomewardType.Label, color = HomewardColors.Primary,
                                    modifier = Modifier.clickable { showRecommended = false; showSafePlace = false }.padding(horizontal = 8.dp, vertical = 8.dp))
                            }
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

    popup?.let {
        val shape = RoundedCornerShape(22.dp)
        AlertDialog(onDismissRequest = { popup = null }, modifier = Modifier.border(2.dp, HomewardColors.Text, shape), shape = shape, containerColor = HomewardColors.Surface, tonalElevation = 0.dp,
            confirmButton = { TextButton({ popup = null }) { Text("OK", style = HomewardType.Label, color = HomewardColors.Primary) } },
            text = { Text(it, style = HomewardType.Body, modifier = Modifier.verticalScroll(rememberScrollState())) })
    }
}
