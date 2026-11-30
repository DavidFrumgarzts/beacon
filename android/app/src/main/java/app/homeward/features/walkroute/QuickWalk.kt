package app.homeward.features.walkroute

import app.homeward.device.GeoPoint
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.decodeFromStream
import java.io.InputStream
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.roundToInt

// PURE LOGIC, no AI: the quick walk. A routing server (OpenStreetMap's, OSRM, free, no key) answers in about a
// second; Beacon's own router (WalkRouter) needs every street of the area first, which takes far longer. So the
// quick walk is asked for first and used only when its line touches no area to avoid; otherwise Beacon's own
// router works out the way around. The server knows nothing about the areas to avoid: the check is done here.
// Tested in QuickWalkTest.

@Serializable private data class QuickLine(val coordinates: List<List<Double>> = emptyList()) // [[lng, lat], ...]
@Serializable private data class QuickRoute(val distance: Double = 0.0, val geometry: QuickLine = QuickLine())
@Serializable private data class QuickReply(val code: String? = null, val routes: List<QuickRoute> = emptyList())

object QuickWalk {
    const val SAMPLE_M = 15.0 // how often the line is tested against the areas to avoid

    private val json = Json { ignoreUnknownKeys = true }

    // The question to the routing server: the walk between the two points, with its whole line.
    fun url(from: GeoPoint, to: GeoPoint): String = String.format(Locale.US,
        "https://routing.openstreetmap.de/routed-foot/route/v1/foot/%.6f,%.6f;%.6f,%.6f?overview=full&geometries=geojson&steps=false",
        from.lng, from.lat, to.lng, to.lat)

    // The answer as a walk, or null when it isn't one. Minutes at Beacon's walking pace (80 m a minute, as
    // WalkRouter), not the server's.
    @OptIn(ExperimentalSerializationApi::class)
    fun read(answer: InputStream): WalkRoute? {
        val reply = runCatching { json.decodeFromStream<QuickReply>(answer) }.getOrNull() ?: return null
        val route = reply.routes.firstOrNull()?.takeIf { reply.code == null || reply.code == "Ok" } ?: return null
        val path = route.geometry.coordinates.map { if (it.size < 2) return null else GeoPoint(it[1], it[0]) }
        if (path.size < 2 || route.distance <= 0) return null
        return WalkRoute(path, route.distance.roundToInt(), (route.distance / 80).roundToInt(), 0)
    }

    // Does the line touch an area to avoid? Every point of the line is tested, and between two points one every
    // 15 m, so a corner of an area cut between two points is seen too. `avoid` = the areas, each [[lat, lng], ...].
    fun touches(path: List<GeoPoint>, avoid: List<List<List<Double>>>): Boolean {
        if (avoid.isEmpty()) return false
        fun inAny(p: GeoPoint) = avoid.any { WalkRouter.inside(p, it) }
        if (path.any(::inAny)) return true
        for (i in 1 until path.size) {
            val a = path[i - 1]
            val b = path[i]
            val parts = ceil(a.metersTo(b) / SAMPLE_M).toInt()
            for (k in 1 until parts) {
                val t = k.toDouble() / parts
                if (inAny(GeoPoint(a.lat + (b.lat - a.lat) * t, a.lng + (b.lng - a.lng) * t))) return true
            }
        }
        return false
    }
}
