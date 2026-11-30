package app.homeward.features.safetymap

import android.graphics.Color as AColor
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.annotation.SuppressLint
import android.view.MotionEvent
import android.view.ViewConfiguration
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView
import app.homeward.device.GeoPoint
import app.homeward.features.safetypack.SafePlace
import app.homeward.features.safetypack.SafetyZone
import app.homeward.features.safetypack.ZoneLevel
import app.homeward.features.offlinemap.MapStyle
import org.osmdroid.util.BoundingBox
import org.osmdroid.views.CustomZoomButtonsController
import org.osmdroid.views.MapView
import org.osmdroid.events.MapEventsReceiver
import org.osmdroid.views.overlay.MapEventsOverlay
import org.osmdroid.views.overlay.Marker
import org.osmdroid.views.overlay.Polygon
import org.osmdroid.views.overlay.Polyline
import org.osmdroid.util.GeoPoint as OsmPoint
import kotlin.math.hypot

// A real map (Google Maps-like style, see offlinemap/MapStyle.kt; works offline once saved) with the pack's zones drawn on it (green / yellow / red),
// your position, the place she is staying (a small home pin, when she saved one), and optionally a highlighted safe place. Used full-screen and as the Home preview.
// With `fit` (another city's areas, cityareas/; or a walk, walkroute/) the map shows those points instead of following `center`.
// With `route` it draws the walk to a place she typed into Ask Beacon: a blue line around the red areas, the shortest
// way as grey dashes, and a dark dot on the place.
// With `follow` (the walking view) the map stays close in on her and turns the way she faces, until she moves it herself.
@SuppressLint("ClickableViewAccessibility") // the touch listener only watches; the map handles the touch itself
@Composable
fun SafetyMapView(
    center: GeoPoint,
    zones: List<SafetyZone>,
    modifier: Modifier = Modifier,
    you: GeoPoint? = null,
    highlight: SafePlace? = null,
    interactive: Boolean = true,
    // Pixels hidden by Home's bottom bar (and the card over it) and by its top bar. The map's middle moves to the
    // middle of what is left, so "you" and a fitted route stay in view.
    bottomCoveredPx: Int = 0,
    topCoveredPx: Int = 0,
    highlightRing: Boolean = false, // the recommended place's yellow ring (blinks: Home toggles this)
    fit: List<GeoPoint>? = null,    // show all of these points, zoomed out as far as needed (city scale at most)
    onZoneTap: ((SafetyZone) -> Unit)? = null, // a tap on a zone or its label
    stay: GeoPoint? = null,         // the place she is staying (stay/): a small blue home pin
    stayLabel: String = "",         // shown when she taps that pin
    fitMaxZoom: Double = 14.0,      // how close `fit` may zoom in (a walk needs street scale)
    route: List<GeoPoint>? = null,     // the walk, in blue
    shortest: List<GeoPoint>? = null,  // the shortest way, grey dashes (pass it only when it differs)
    destination: GeoPoint? = null,     // where the walk ends: a dark dot
    destinationLabel: String = "",     // shown when she taps that dot
    // A single tap on the map itself (not on a zone or a pin, which keep their own taps), with the zoom at that moment.
    onMapTap: ((GeoPoint, Double) -> Unit)? = null,
    // The map centers on `center` once for each value of this, so it never jumps back while she pans around.
    centerKey: Any? = null,
    // Which way she faces (degrees from north, null = not known). A State, read only by the little effect below:
    // the compass changes it about 10 times a second and must not redraw every pin and zone each time.
    heading: State<Float?>? = null,
    navigating: Boolean = false,          // the walking view is open
    following: Boolean = false,           // and the map is on her: false once she has moved it herself
    navZoom: Double = NAV_ZOOM,
    onMovedByHand: () -> Unit = {},       // her finger moved the map (never called when Beacon moves it)
) {
    val parts = remember { MapParts() }
    val turnMap by rememberUpdatedState(navigating && following)
    val moved by rememberUpdatedState(onMovedByHand)
    // Turning only moves what is already drawn: the arrow, and the map itself in the walking view.
    LaunchedEffect(heading) {
        snapshotFlow { heading?.value to turnMap }.collect { (degrees, turn) -> parts.turn(degrees, turn) }
    }
    AndroidView(modifier = modifier, factory = { ctx ->
        MapView(ctx).apply {
            setTileSource(MapStyle.tiles)
            zoomController.setVisibility(CustomZoomButtonsController.Visibility.NEVER) // clean look, pinch to zoom
            // Her finger, not the map's own "scrolled" event, which also comes when Beacon moves the map.
            var downX = 0f; var downY = 0f
            val slop = ViewConfiguration.get(ctx).scaledTouchSlop
            setOnTouchListener { _, e ->
                when (e.actionMasked) {
                    MotionEvent.ACTION_DOWN -> { downX = e.x; downY = e.y }
                    MotionEvent.ACTION_POINTER_DOWN -> moved()
                    MotionEvent.ACTION_MOVE -> if (hypot(e.x - downX, e.y - downY) > slop) moved()
                }
                false // the map still gets every touch
            }
            parts.map = this
        }
    }) { map ->
        map.setMultiTouchControls(interactive)
        map.isClickable = interactive
        map.setMapCenterOffset(0, (topCoveredPx - bottomCoveredPx) / 2)
        if (navigating) {
            val tag = if (following) "on her $navZoom" else "moved by hand"
            if (map.tag != tag) { map.tag = tag; if (following) map.controller.setZoom(navZoom) } // Navigate, or Recenter
            if (following) (you ?: center).let { map.controller.setCenter(OsmPoint(it.lat, it.lng)) }
        } else {
            map.mapOrientation = 0f // north up again, before a route is fitted (MapFit assumes it)
            if (fit == null) {
                if (map.tag != listOf(centerKey)) {
                    map.tag = listOf(centerKey)
                    map.controller.setZoom(16.5)
                    map.controller.setCenter(OsmPoint(center.lat, center.lng))
                }
            } else if (map.tag != Triple(fit, topCoveredPx, bottomCoveredPx)) {
                // Once per set of points (and per size of the bars), so the map doesn't jump back while she pans around.
                map.tag = Triple(fit, topCoveredPx, bottomCoveredPx)
                map.controller.setZoom(12.0)
                map.controller.setCenter(OsmPoint(center.lat, center.lng))
                if (fit.size > 1) map.post {
                    if (map.tag is String) return@post // she tapped Navigate before this ran
                    val box = MapFit.box(fit, map.height, topCoveredPx, bottomCoveredPx)
                    map.zoomToBoundingBox(BoundingBox(box.north, box.east, box.south, box.west), false, 0, fitMaxZoom, null)
                }
            }
        }
        map.overlays.clear() // map credit is drawn by HomeScreen, above the bottom bar
        // Under everything else, so zones and pins get the tap first. Only a single tap: a double tap still zooms.
        if (onMapTap != null) map.overlays.add(MapEventsOverlay(object : MapEventsReceiver {
            override fun singleTapConfirmedHelper(p: OsmPoint): Boolean { onMapTap(GeoPoint(p.latitude, p.longitude), map.zoomLevelDouble); return true }
            override fun longPressHelper(p: OsmPoint) = false
        }))
        zones.forEach { zone -> map.overlays.add(zoneShape(zone).apply { if (onZoneTap != null) setOnClickListener { _, _, _ -> onZoneTap(zone); true } }) }
        zones.filter { it.level != ZoneLevel.Safer }.forEach { zone ->
            map.overlays.add(zoneLabel(map, zone).apply { if (onZoneTap != null) setOnMarkerClickListener { _, _ -> onZoneTap(zone); true } })
        }
        shortest?.let { map.overlays.add(line(it, AColor.rgb(94, 104, 128), dashed = true)) } // HomewardColors.TextMuted
        route?.let { map.overlays.add(line(it, AColor.rgb(47, 107, 255), dashed = false)) }   // HomewardColors.Primary
        destination?.let { map.overlays.add(pin(map, it, destinationLabel).apply { icon = DestinationPin.make(map.context.resources); setAnchor(Marker.ANCHOR_CENTER, Marker.ANCHOR_CENTER) }) }
        stay?.let { map.overlays.add(pin(map, it, stayLabel).apply { icon = HomePin.make(map.context.resources); setAnchor(Marker.ANCHOR_CENTER, Marker.ANCHOR_CENTER) }) }
        // Flat = it turns with the map, so `rotation` is always measured from north. osmdroid counts it the other way round.
        parts.you = you?.let { pin(map, it, "You").apply { icon = YouPin.make(map.context.resources); setAnchor(Marker.ANCHOR_CENTER, Marker.ANCHOR_CENTER); isFlat = true } }
        parts.you?.let { map.overlays.add(it) }
        highlight?.let {
            if (highlightRing) map.overlays.add(ring(it.lat, it.lng))
            map.overlays.add(pin(map, GeoPoint(it.lat, it.lng), it.name))
        }
        parts.turn(Snapshot.withoutReadObservation { heading?.value }, navigating && following)
        map.invalidate()
    }
}

const val NAV_ZOOM = 18.5     // the walking view is close in: the next few streets
const val NAV_FAR_ZOOM = 16.5 // away from the line it looks from higher up, so the line stays in view

// The drawn map and her arrow, kept so a compass reading only turns them.
private class MapParts {
    var map: MapView? = null
    var you: Marker? = null

    // Her arrow points the way she faces. With `turnMap` the map turns too, so that way is up; once she has moved
    // the map it stays as it is.
    fun turn(heading: Float?, turnMap: Boolean) {
        val map = map ?: return
        you?.rotation = -(heading ?: 0f)
        if (turnMap) map.mapOrientation = -(heading ?: 0f)
        map.invalidate()
    }
}

// The yellow "go here" ring around the recommended place (Figma yellow, same as HomewardColors.Yellow).
private fun ring(lat: Double, lng: Double) = Polygon().apply {
    points = Polygon.pointsAsCircle(OsmPoint(lat, lng), 35.0)
    fillPaint.color = AColor.argb(70, 224, 161, 15)
    outlinePaint.color = AColor.rgb(224, 161, 15)
    outlinePaint.strokeWidth = 6f
}

// A walk drawn on the streets. Nothing opens when she taps it.
private fun line(path: List<GeoPoint>, color: Int, dashed: Boolean) = Polyline().apply {
    setPoints(path.map { OsmPoint(it.lat, it.lng) })
    outlinePaint.color = color
    outlinePaint.strokeWidth = if (dashed) 8f else 12f
    outlinePaint.strokeCap = Paint.Cap.ROUND
    outlinePaint.strokeJoin = Paint.Join.ROUND
    if (dashed) outlinePaint.pathEffect = DashPathEffect(floatArrayOf(18f, 22f), 0f)
    setInfoWindow(null)
}

// Zone polygon colored by level: soft fill + solid outline.
private fun zoneShape(zone: SafetyZone) = Polygon().apply {
    points = zone.polygon.map { OsmPoint(it[0], it[1]) }
    val rgb = when (zone.level) {
        ZoneLevel.Safer -> AColor.rgb(30, 158, 98)
        ZoneLevel.Careful -> AColor.rgb(224, 161, 15)
        ZoneLevel.Avoid -> AColor.rgb(217, 43, 51)
    }
    fillPaint.color = AColor.argb(45, AColor.red(rgb), AColor.green(rgb), AColor.blue(rgb))
    outlinePaint.color = rgb
    outlinePaint.strokeWidth = 4f
    title = zone.name
}

private fun pin(map: MapView, p: GeoPoint, label: String) = Marker(map).apply {
    position = OsmPoint(p.lat, p.lng)
    title = label
    setAnchor(Marker.ANCHOR_CENTER, Marker.ANCHOR_BOTTOM)
}

// Citizen-style label pinned at the zone's center, e.g. "R. dos Inválidos · after 11pm".
private fun zoneLabel(map: MapView, zone: SafetyZone) = Marker(map).apply {
    val lat = zone.polygon.map { it[0] }.average()
    val lng = zone.polygon.map { it[1] }.average()
    position = OsmPoint(lat, lng)
    val dot = if (zone.level == ZoneLevel.Avoid) AColor.rgb(217, 43, 51) else AColor.rgb(224, 161, 15)
    val hours = if (zone.riskyFromHour == 0 && zone.riskyToHour == 24) "" else " · after ${app.homeward.features.home.NearbyFeed.clock(zone.riskyFromHour)}"
    icon = ZoneLabel.make(map.context.resources, zone.name.replace("Rua ", "R. ") + hours, dot)
    setAnchor(Marker.ANCHOR_CENTER, Marker.ANCHOR_CENTER)
    setInfoWindow(null) // label only, no popup
}
