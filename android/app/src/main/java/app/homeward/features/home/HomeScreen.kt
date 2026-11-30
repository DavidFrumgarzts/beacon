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
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import app.homeward.design.HomewardColors
import app.homeward.design.components.pictureBox
import app.homeward.app.AppServices
import app.homeward.design.HomewardType
import app.homeward.design.components.rememberBlinkOn
import app.homeward.features.scancheck.RecommendedPlace
import app.homeward.device.GeoPoint
import app.homeward.features.checkin.CheckInSender
import app.homeward.features.cityareas.CityArea
import app.homeward.features.cityareas.CityAreaDetails
import app.homeward.features.cityareas.CityAreaLookup
import app.homeward.features.cityareas.CityAreas
import app.homeward.features.cityareas.CityLookCard
import app.homeward.features.incident.contracts.IncidentPhase
import app.homeward.features.lapamap.Heading
import app.homeward.features.nearhelp.NearHelp
import app.homeward.features.offlinemap.MapStyle
import app.homeward.features.policecall.PoliceCaller
import app.homeward.features.safeplace.SafePlacePicker
import app.homeward.features.safetymap.ApproachDetector
import app.homeward.features.safetymap.NAV_FAR_ZOOM
import app.homeward.features.safetymap.NAV_ZOOM
import app.homeward.features.safetymap.SafetyMapView
import app.homeward.features.safetymap.ZoneChecker
import app.homeward.features.safetymap.ZoneWarningWriter
import app.homeward.features.safetypack.ZoneLevel
import app.homeward.features.stay.StayPlaces
import app.homeward.features.walkroute.CurrentWalk
import app.homeward.features.walkroute.FoundPlace
import app.homeward.features.walkroute.GuideStrip
import app.homeward.features.walkroute.NavProgress
import app.homeward.features.walkroute.RecenterButton
import app.homeward.features.walkroute.TapPlace
import app.homeward.features.walkroute.WalkTo
import app.homeward.features.walkroute.WalkToCard
import app.homeward.features.walkroute.WalkToFinder
import kotlinx.coroutines.launch
import java.util.Calendar

// Home is the map, calm like a maps app, with the same layout as the iPhone: the map fills the screen, one "Ask Beacon
// anything" bar floats on top and one bar at the bottom (Help, People, SOS, Home, More). Everything else opens in a
// card over the bottom bar only when asked for. The map starts on you and is then yours to move; a red-zone alert
// shows under the Ask bar (plus a buzz) when you walk toward one.
// `highlightName` is a place Beacon recommended (Ask Beacon or a scan): it blinks yellow on the map until you close its card.
// `lookCity` is another city Ask Beacon looked up (cityareas/): the map opens there with its areas to avoid in red,
// with a card over the bottom bar with "Back to you". Everything else on Home stays about where you are.
// A walk (walkroute/CurrentWalk) comes from Ask Beacon, the house on the bar, a tap on a named place on the map
// (walkroute/TapPlace) or "Walk there" on a place's card. Its card has "Navigate": the card and the Ask bar go away
// and the map follows her close in. The warnings stay on top, and the bottom bar says how far is left, with End.
// SOS stays where it always is. An SOS or Android's Back goes back to the card; the route and its late clock go on.
// The place she is staying (stay/) is a small blue home pin, and the house on the bar shows the walk there.
// This file only wires the pieces together.
@Composable
fun HomeScreen(onSos: () -> Unit, onEditContacts: () -> Unit, onAsk: (String) -> Unit, onScan: () -> Unit, onStay: () -> Unit, highlightName: String = "", lookCity: String = "") {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val pack = remember { AppServices.packStore.load() }
    val stay by AppServices.stay.place.collectAsState() // the place she is staying, if she saved one
    val current by CurrentWalk.state.collectAsState()   // the walk on the map, kept outside this screen
    val walk = current.way
    val navigating = current.navigating && walk != null
    val incident by AppServices.incident.view.collectAsState()
    // Your position: starts at the last known fix, then follows GPS live while Home is open.
    var here by remember { mutableStateOf(AppServices.location.lastKnown() ?: GeoPoint(pack.zones.first().polygon[0][0], pack.zones.first().polygon[0][1])) }
    // Does Beacon know where she is yet? Until it does, a quiet line under the Ask bar says so.
    var located by remember { mutableStateOf(AppServices.location.lastKnown() != null) }
    var resumes by remember { mutableIntStateOf(0) } // looked at again each time she comes back, e.g. from the settings
    LifecycleResumeEffect(Unit) { resumes++; onPauseOrDispose { } }
    val locationAllowed = remember(resumes) { ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
        ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED }
    var fix by remember { mutableStateOf(AppServices.location.lastFix()) } // with its time and how exact it is, for the walking view
    val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
    // The areas to avoid in her city (researchAreas, saved per city) on top of the saved pack's.
    var hereZones by remember { mutableStateOf(AppServices.hereAreas.zonesNear(AppServices.location.lastKnown())) }
    // Only areas within 20 km of her: far-off ones aren't near her (and osmdroid draws them as stray triangles).
    val zones = pack.zones.filter { z -> !located || z.polygon.any { here.metersTo(GeoPoint(it[0], it[1])) < 20_000 } } + hereZones
    // Every area to avoid known now, for the walk's warnings: they change when the city's areas arrive later.
    val avoid = remember(hereZones) { (pack.zones + hereZones).filter { it.level == ZoneLevel.Avoid }.map { it.polygon } }
    val warnings = remember(walk, avoid) { walk?.let { WalkTo.warnings(it, avoid) }.orEmpty() }
    LaunchedEffect(located, stay, (here.lat * 20).toInt(), (here.lng * 20).toInt()) {
        if (located) { AppServices.hereAreas.refresh(here); hereZones = AppServices.hereAreas.zonesNear(here) }
        stay?.let { AppServices.hereAreas.refresh(it.at); hereZones = AppServices.hereAreas.zonesNear(here) }
    }
    // The streets around her and where she's staying, saved while there is internet, for routes without it.
    LaunchedEffect(located, stay) { while (located) { AppServices.saveStreets(here, stay?.at); kotlinx.coroutines.delay(30_000) } }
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

    // The recommended place: a yellow ring that blinks for 8 seconds, then stays until you close its card.
    val recommended = remember(highlightName, places) { RecommendedPlace.byName(highlightName, pack.copy(safePlaces = places)) }
    var showRecommended by remember(recommended) { mutableStateOf(recommended != null) }
    val shown = recommended?.takeIf { showRecommended }
    val ringOn = rememberBlinkOn(shown)
    val sheetPlace = shown?.let {
        val m = here.metersTo(GeoPoint(it.lat, it.lng)).toInt()
        SafePlacePicker.Pick(it, m, "${it.name}, $m m. Beacon recommended it.")
    } ?: safePlace

    // Walking toward a red zone? Buzz once (ApproachDetector decides when) and the banner shows.
    val detector = remember { ApproachDetector() }
    // Which way she faces: the phone's compass in the walking view (if it has one), otherwise the way she walks.
    // Never read while this screen is drawn: SafetyMapView turns the arrow and the map by itself.
    val facing = remember { mutableStateOf<Float?>(null) }
    val compass = navigating && AppServices.compass.exists
    LaunchedEffect(locationAllowed, navigating) {
        var from: GeoPoint? = null // moves on only after a few metres, so GPS shake doesn't spin the arrow
        AppServices.locationUpdates.fixes(if (navigating) 2_000L else 5_000L, if (navigating) 0f else 10f).collect { new ->
            fix = new // also while she stands still in the walking view, or it would say the GPS is lost
            val point = new.point
            val way = from?.let { Heading.between(it, point) }
            if (from == null || way != null) from = point
            if (way != null && !compass) facing.value = way
            here = point; located = true
            val nowHour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
            if (detector.update(point, pack.zones + hereZones, nowHour, System.currentTimeMillis()) != null) AppServices.haptics.warn()
            val to = CurrentWalk.state.value
            if (to.navigating && to.way != null && NavProgress.arrived(to.way.to.at, point, new.accuracyMeters)) CurrentWalk.arrived()
        }
    }
    val view = LocalView.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(compass) {
        if (compass) lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            AppServices.compass.headings(rotation = { view.display?.rotation ?: 0 }, near = { here }).collect { facing.value = it }
        }
    }
    // The screen stays on only while she is being guided, and never for longer than NavProgress.screenOnFor: not
    // after she arrives, ends it or leaves Home.
    val awake = navigating && !current.arrived
    DisposableEffect(view, awake) { onDispose { view.keepScreenOn = false } }
    LaunchedEffect(view, awake, current.navigatingSince) {
        val wait = if (awake && walk != null) NavProgress.screenOnFor(current.navigatingSince, walk.route.minutes, System.currentTimeMillis()) else 0
        view.keepScreenOn = wait > 0
        kotlinx.coroutines.delay(wait)
        view.keepScreenOn = false
    }
    // Looked at again every few seconds, so a lost GPS shows although no new position comes.
    var checkedAt by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(navigating) { while (navigating) { checkedAt = System.currentTimeMillis(); kotlinx.coroutines.delay(5_000) } }
    val status = if (navigating && walk != null) NavProgress.status(fix, walk.line, checkedAt, locationAllowed, current.arrived) else null
    var following by remember(current.id, navigating) { mutableStateOf(true) } // false once she has moved the map herself
    var showSafePlace by remember { mutableStateOf(false) }
    var popup by remember { mutableStateOf<String?>(null) }
    var tapped by remember { mutableStateOf<CityArea?>(null) } // the red area she tapped in another city
    var drawer by remember { mutableStateOf(HomeDrawer.None) } // Help or More, open over the bottom bar
    var topPx by remember { mutableStateOf(0) }    // measured: the Ask bar and what is under it
    var dockPx by remember { mutableStateOf(0) }   // measured: the bottom bar with whatever is open over it
    var restPx by remember { mutableStateOf(0) }   // the same with Help and More closed: what the map keeps clear of
    var look by remember(lookCity) { mutableStateOf(CityAreaLookup.saved(lookCity)) } // null = the normal Home
    val lookZones = remember(look) { look?.let { CityAreas.zones(it) }.orEmpty() }
    // The place the map is pointing at (Beacon recommended it, or she tapped it in Help): its card sits over the bar.
    val pointed = shown?.let { sheetPlace } ?: safePlace?.takeIf { showSafePlace }
    // A walk Home works out itself, one at a time: taps are ignored until it is done.
    var seeking by remember { mutableStateOf(false) }
    var workingOut by remember { mutableStateOf<String?>(null) } // "Working out the way to …", in a card over the bar
    // `loud` = she asked for a walk ("Walk there"): say why when it can't start. A tap on the map may be on nothing, so it stays quiet.
    fun walkThere(loud: Boolean, find: suspend () -> FoundPlace?) {
        if (seeking) return
        if (!located) { if (loud) popup = WalkTo.NO_LOCATION; return }
        seeking = true
        scope.launch {
            try {
                val place = find() ?: return@launch // nothing named there: nothing happens
                workingOut = WalkTo.workingOut(place)
                val sorry = WalkToFinder.walkTo(here, place, pack)
                if (sorry != null) popup = sorry
                else if (!CurrentWalk.state.value.navigating) { showRecommended = false; showSafePlace = false; WalkToFinder.last?.let(CurrentWalk::show) }
            } finally { workingOut = null; seeking = false }
        }
    }
    // One tap on the house: the walk back to where she's staying. No address saved yet: ask for it.
    fun goHome() {
        if (seeking || navigating) return
        val home = stay
        if (home == null) { drawer = HomeDrawer.None; onStay(); return }
        // Not `here`: that can be the phone's last known place, hours old.
        val now = AppServices.location.recentFix()
        if (now == null) { popup = HomeText.NO_FIX; return }
        here = now.point; located = true
        if (NavProgress.arrived(home.at, now.point, now.accuracyMeters)) { popup = HomeText.ALREADY_THERE; return }
        look = null; drawer = HomeDrawer.None
        walkThere(loud = true) { FoundPlace(home.name, home.at) }
    }
    BackHandler(navigating) { CurrentWalk.backToCard() } // the same route, the same clock
    BackHandler(drawer != HomeDrawer.None) { drawer = HomeDrawer.None }

    Box(Modifier.fillMaxSize()) {
        val looking = look.takeIf { !navigating }
        val you = here.takeIf { located }
        val pin = shown ?: if (showSafePlace) safePlace?.place else null // a place to get help she asked to see
        if (looking != null) {
            // Another city: its areas in red, the map fitted around them (or on its center when there are none).
            SafetyMapView(looking.city.at, lookZones, Modifier.fillMaxSize(), you = you, bottomCoveredPx = restPx, topCoveredPx = topPx,
                fit = lookZones.flatMap { z -> z.polygon.map { GeoPoint(it[0], it[1]) } }.ifEmpty { listOf(looking.city.at) },
                onZoneTap = { zone -> looking.areas.firstOrNull { it.name == zone.name }?.let { tapped = it } },
                stay = stay?.at, stayLabel = stay?.let { StayPlaces.pinLabel(it) }.orEmpty(), heading = facing)
        }
        // The walk she asked for: the whole route in view, or close in on her once she taps Navigate.
        else if (walk != null) {
            SafetyMapView(walk.line[walk.line.size / 2], zones, Modifier.fillMaxSize(), you = you, bottomCoveredPx = restPx, topCoveredPx = topPx,
                highlight = pin, highlightRing = shown != null && ringOn,
                fit = walk.line + listOfNotNull(pin?.let { GeoPoint(it.lat, it.lng) }), fitMaxZoom = 17.0, route = walk.line, shortest = walk.shortestLine,
                destination = walk.to.at, destinationLabel = walk.to.name,
                stay = stay?.at, stayLabel = stay?.let { StayPlaces.pinLabel(it) }.orEmpty(),
                heading = facing, navigating = navigating, following = following,
                navZoom = if (status == NavProgress.Status.OffLine) NAV_FAR_ZOOM else NAV_ZOOM, onMovedByHand = { following = false })
        } else {
            val center = shown?.let { GeoPoint((here.lat + it.lat) / 2, (here.lng + it.lng) / 2) } ?: here
            SafetyMapView(center, zones, Modifier.fillMaxSize(), you = you, highlight = pin,
                bottomCoveredPx = restPx, topCoveredPx = topPx, highlightRing = shown != null && ringOn,
                centerKey = listOf(located, shown?.name), // on her once GPS answers, and on a place Beacon just recommended
                stay = stay?.at, stayLabel = stay?.let { StayPlaces.pinLabel(it) }.orEmpty(), heading = facing,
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
            if (navigating) GuideStrip(warnings, status?.message) else HomeAskBar(onAsk = { onAsk("") })
            redZone?.let { zone ->
                RedZoneBanner(zone, ZoneChecker.distanceToZone(here, zone).toInt(), onClick = {
                    scope.launch {
                        showSafePlace = true; drawer = HomeDrawer.None
                        popup = ZoneWarningWriter.write(zone) + "\n\n" + zone.reasons.joinToString("\n") { "• $it" } +
                            (safePlace?.let { "\n\nGo to: ${it.reason}" } ?: "")
                    }
                })
            }
            if (!navigating) HomeText.locationHint(locationAllowed, located)?.let { HomeHint(it) }
            val legend = HomeText.legend(zones)
            if (redZone == null && walk == null && looking == null && legend.isNotEmpty()) MapLegend(legend)
        }

        if (navigating && !following) RecenterButton(onClick = { following = true },
            Modifier.align(Alignment.BottomEnd).padding(bottom = with(LocalDensity.current) { dockPx.toDp() } + 26.dp, end = 16.dp)) // clear of the map credit

        // Bottom: the bar, and over it one card at a time: Help, More, or what the map is showing.
        Column(
            Modifier.align(Alignment.BottomCenter).onSizeChanged { dockPx = it.height; if (drawer == HomeDrawer.None) restPx = it.height }
                .navigationBarsPadding().padding(start = 16.dp, end = 16.dp, bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            when (drawer) {
                HomeDrawer.Help -> HomeDrawerBox("Help near you", onClose = { drawer = HomeDrawer.None }) {
                    HelpDrawer(
                        police = police.label, place = sheetPlace,
                        onPlace = { showSafePlace = true; drawer = HomeDrawer.None; popup = sheetPlace?.reason },
                        onImOk = {
                            scope.launch {
                                popup = if (AppServices.contacts.all().isEmpty()) "Add someone first, in People."
                                else app.homeward.features.sos.AlertWording.imOk(CheckInSender.send())
                            }
                        },
                        onPolice = { PoliceCaller.dial(context, police.number) },
                    )
                }
                HomeDrawer.More -> HomeDrawerBox("More", onClose = { drawer = HomeDrawer.None }) {
                    val embassy = pack.embassyName.takeIf { !far && it.isNotBlank() && pack.embassyPhone.isNotBlank() }
                    MoreDrawer(
                        onScan = onScan, stay = stay?.name, onStay = { drawer = HomeDrawer.None; onStay() },
                        ambulance = ambulance.label, onAmbulance = { PoliceCaller.dial(context, ambulance.number) },
                        embassy = embassy, onEmbassy = { PoliceCaller.dial(context, pack.embassyPhone) },
                        phrases = !far && pack.localPhrases.isNotEmpty(),
                        onPhrases = { popup = pack.localPhrases.joinToString("\n\n") { "${it.local}\n${it.english}" } },
                    )
                }
                HomeDrawer.None -> when {
                    navigating -> Unit // the bar itself says how far is left
                    looking != null -> HomeDrawerBox(null, onClose = {}) { CityLookCard(looking, onBack = { look = null }) }
                    // Before a place's card, as on the iPhone: while the route is on the map, nothing else may take
                    // the place of its warnings. The place's card shows once she closes the route.
                    walk != null -> WalkToCard(walk, warnings, planning = workingOut != null,
                        onNavigate = { if (!seeking) CurrentWalk.navigate(System.currentTimeMillis()) }, onClose = { CurrentWalk.close() })
                    workingOut != null -> HomeDrawerBox(null, onClose = {}) {
                        Text(workingOut.orEmpty(), style = HomewardType.Small, color = HomewardColors.Text,
                            modifier = Modifier.fillMaxWidth().pictureBox(RoundedCornerShape(22.dp)).padding(14.dp))
                    }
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
                goingHome = seeking || navigating, onHome = { goHome() },
                onMore = { drawer = drawer.tap(HomeDrawer.More) },
                guide = status?.let { Guide(walk?.to?.name.orEmpty(), it.distance, it.minutes, current.arrived) },
                onEnd = { CurrentWalk.close() },
            )
        }
    }

    popup?.let { HomePopup(onClose = { popup = null }) { Text(it, style = HomewardType.Body) } }
    tapped?.let { HomePopup(onClose = { tapped = null }) { CityAreaDetails(it) } }
}

@Composable
private fun HomePopup(onClose: () -> Unit, content: @Composable () -> Unit) {
    val shape = RoundedCornerShape(22.dp)
    AlertDialog(onDismissRequest = onClose, modifier = Modifier.border(2.dp, HomewardColors.Text, shape), shape = shape, containerColor = HomewardColors.Surface, tonalElevation = 0.dp,
        confirmButton = { TextButton(onClose) { Text("OK", style = HomewardType.Label, color = HomewardColors.Primary) } },
        text = { Box(Modifier.verticalScroll(rememberScrollState())) { content() } })
}
