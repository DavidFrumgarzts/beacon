package app.homeward.features.walkroute

import app.homeward.device.GeoPoint
import kotlinx.serialization.Serializable
import kotlin.math.abs
import kotlin.math.cos

// PURE LOGIC: streets saved on the phone while online, so Beacon's own router works with no connection. Which places
// need saving, which saved areas a walk can use, and the walk itself. The same rules as the iPhone
// (Logic/City/SavedStreets.swift). Files: StreetStore. Street data © OpenStreetMap contributors (ODbL).
// Tested in SavedStreetsTest.
object SavedStreets {
    @Serializable
    data class Area(val id: String, val box: List<Double>, val savedAt: Long) // box = [south, west, north, east]

    val RADII = listOf(2000.0, 1000.0)        // a big, dense city can be too much for the map servers: then the smaller one
    const val SPARE_M = 500.0                 // saved again before she walks out of it
    const val FRESH_FOR = 30 * 86_400_000L
    const val KEEP_AREAS = 6
    const val WAIT_AFTER_FAIL = 3 * 60_000L
    // Farther than this from the connected streets, a route would start or end somewhere else: there is none.
    const val MAX_SNAP_M = 250.0

    fun box(around: GeoPoint, radius: Double): List<Double> = WalkRouter.box(around, around, radius)

    // Is the point in the box, at least `spare` metres from its edges?
    fun covers(box: List<Double>, p: GeoPoint, spare: Double = 0.0): Boolean {
        if (box.size != 4) return false
        val dLat = spare / 111_320
        val dLng = spare / (111_320 * maxOf(0.01, cos(Math.toRadians(p.lat))))
        return p.lat >= box[0] + dLat && p.lat <= box[2] - dLat && p.lng >= box[1] + dLng && p.lng <= box[3] - dLng
    }

    // The first of these places (where she is, where she's staying) with no fresh streets around it.
    fun needed(places: List<GeoPoint>, areas: List<Area>, now: Long): GeoPoint? =
        places.firstOrNull { p -> areas.none { now - it.savedAt < FRESH_FOR && covers(it.box, p, SPARE_M) } }

    // The saved areas for a walk, or null when one of its ends isn't saved. Old streets are better than none.
    fun areas(a: GeoPoint, b: GeoPoint, all: List<Area>): List<Area>? {
        if (all.none { covers(it.box, a) } || all.none { covers(it.box, b) }) return null
        return all.filter {
            it.box[0] <= maxOf(a.lat, b.lat) && it.box[2] >= minOf(a.lat, b.lat) && it.box[1] <= maxOf(a.lng, b.lng) && it.box[3] >= minOf(a.lng, b.lng)
        }
    }

    // Around the same place (within about 50 m) and no bigger than the new one: the new one replaces it.
    fun replaces(new: List<Double>, old: List<Double>): Boolean {
        if (old.size != 4 || new.size != 4) return true
        val sameMiddle = abs(old[0] + old[2] - new[0] - new[2]) < 0.001 && abs(old[1] + old[3] - new[1] - new[3]) < 0.001
        return sameMiddle && old[2] - old[0] <= new[2] - new[0] + 0.0001
    }

    // What to delete once there are more than KEEP_AREAS: the oldest, but never the ones around `keep`.
    fun toDrop(all: List<Area>, keep: List<GeoPoint>): List<Area> =
        if (all.size <= KEEP_AREAS) emptyList()
        else all.filter { a -> keep.none { covers(a.box, it) } }.sortedBy { it.savedAt }.take(all.size - KEEP_AREAS)

    // Only what this app's router reads (WalkRouter.walkable and safetyFactor), to keep the files small.
    private val TAGS = setOf("highway", "lit", "service", "tunnel", "foot", "access")
    fun slim(ways: List<StreetWay>): List<StreetWay> =
        ways.filter { it.geometry.size >= 2 }.map { w -> StreetWay(w.tags.filterKeys { it in TAGS }, w.geometry) }

    // The walk around `avoid` on these streets (and the shortest, to compare), or null when they don't connect the
    // two places. Never a guess: if an end is far from the connected streets (two saved areas with a gap between
    // them), there is no route. A short walk doesn't need the whole area's streets, so only those near it are used.
    fun walk(ways: List<StreetWay>, from: GeoPoint, to: GeoPoint, avoid: List<List<List<Double>>>): Pair<WalkRoute, WalkRoute?>? {
        val box = WalkRouter.box(from, to)
        val graph = WalkRouter.graph(ways.filter { w -> w.geometry.any { it != null && covers(box, GeoPoint(it.lat, it.lon)) } }, avoid)
        val found = WalkRouter.between(graph, from, to) ?: return null
        val path = found.first.path
        return found.takeIf { from.metersTo(path.first()) <= MAX_SNAP_M && to.metersTo(path.last()) <= MAX_SNAP_M }
    }
}
