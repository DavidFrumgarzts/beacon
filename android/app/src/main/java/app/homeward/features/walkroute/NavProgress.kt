package app.homeward.features.walkroute

import app.homeward.device.GeoPoint
import app.homeward.features.home.NearbyFeed
import app.homeward.features.incident.contracts.LocationFix
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.roundToInt

// PURE LOGIC: what the walking view says: how far is left, whether she is on the blue line, and whether she has
// arrived. Distances only: no turns and no street names, because a wrong one would send her the wrong way, and never
// a new route. The same rules and words as the iPhone (Logic/City/WalkGuide.swift). Tested in NavProgressTest.
object NavProgress {
    const val ARRIVED_M = 60.0
    const val GOOD_READING_M = 60f // a reading less exact than this can't say how far is left, or that she has arrived
    const val OFF_M = 50.0
    const val OLD_MILLIS = 60_000L
    const val EXTRA_MINUTES = 20

    // left = metres of the line still to walk; off = metres from her to the line.
    data class Spot(val left: Double, val off: Double)

    // Measured to the line itself, not its corners. Where the line passes the same spot twice, the first time
    // counts, so what is left is never too little.
    fun spot(line: List<GeoPoint>, p: GeoPoint): Spot? {
        if (line.isEmpty()) return null
        // Flat metres around her (she is 0, 0): exact enough for a walk.
        val ky = 111_195.0
        val kx = ky * cos(Math.toRadians(p.lat))
        val pts = line.map { (it.lng - p.lng) * kx to (it.lat - p.lat) * ky }
        if (pts.size == 1) return Spot(0.0, hypot(pts[0].first, pts[0].second))
        var total = 0.0
        val hits = ArrayList<Pair<Double, Double>>() // each piece of the line: how near it comes, and how far along that is
        for (i in 1 until pts.size) {
            val (ax, ay) = pts[i - 1]
            val dx = pts[i].first - ax
            val dy = pts[i].second - ay
            val length = hypot(dx, dy)
            val t = if (length == 0.0) 0.0 else (-(ax * dx + ay * dy) / (length * length)).coerceIn(0.0, 1.0)
            hits.add(hypot(ax + t * dx, ay + t * dy) to total + t * length)
            total += length
        }
        val near = hits.minOf { it.first } + 15 // GPS can't tell lines this close apart
        val hit = hits.dropWhile { it.first > near }.takeWhile { it.first <= near }.minBy { it.first }
        return Spot(total - hit.second, hit.first)
    }

    sealed interface Status {
        data class Going(val metres: Int) : Status
        data object OffLine : Status
        data object Finding : Status
        data object Lost : Status
        data object LocationOff : Status
        data object Arrived : Status

        // The line over the map; null while she is on the blue line. Off the line it never says "go back": the
        // straight way back could cross an area to avoid.
        val message: String? get() = when (this) {
            is Going -> null
            OffLine -> "You're off the blue line."
            Finding -> "Finding where you are…"
            Lost -> "GPS lost. The map may be behind."
            LocationOff -> "Location is off. Turn it on in Settings."
            Arrived -> "You've arrived."
        }

        // How far and how long is left, only while that is known.
        val distance: String? get() = (this as? Going)?.let { NearbyFeed.distance(it.metres) }
        val minutes: String? get() = (this as? Going)?.let { "${minutes(it.metres)} min" }
    }

    // Beacon's walking pace (as WalkRouter), never "0 min".
    fun minutes(metres: Int): Int = (metres / 80.0).roundToInt().coerceAtLeast(1)

    // Says how far is left, or that she left the line, only from a good, new reading.
    fun status(fix: LocationFix?, line: List<GeoPoint>, now: Long, allowed: Boolean, arrived: Boolean): Status {
        if (arrived) return Status.Arrived
        if (!allowed) return Status.LocationOff
        if (fix == null) return Status.Finding
        if (now - fix.takenAtMillis > OLD_MILLIS) return Status.Lost
        val accuracy = fix.accuracyMeters?.takeIf { it <= GOOD_READING_M } ?: return Status.Finding
        val spot = spot(line, fix.point) ?: return Status.Finding
        if (spot.off > maxOf(OFF_M, 2.0 * accuracy)) return Status.OffLine
        return Status.Going(((spot.left / 10).roundToInt() * 10).coerceAtLeast(10))
    }

    // Within 60 m of the place, by a reading known to be good.
    fun arrived(to: GeoPoint, here: GeoPoint, accuracyMeters: Float?): Boolean =
        accuracyMeters != null && accuracyMeters <= GOOD_READING_M && here.metersTo(to) <= ARRIVED_M

    // How long the screen stays on: 20 minutes past the planned time, counted from when she pressed Navigate, so a
    // walk she forgot to end can't empty the battery.
    fun screenOnFor(startedAt: Long, minutes: Int, now: Long): Long = (startedAt + (minutes + EXTRA_MINUTES) * 60_000L - now).coerceAtLeast(0)
}
