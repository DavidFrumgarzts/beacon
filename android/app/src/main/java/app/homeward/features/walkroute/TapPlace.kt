package app.homeward.features.walkroute

import app.homeward.device.GeoPoint
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.decodeFromStream
import java.io.InputStream
import java.util.Locale

// PURE LOGIC, no AI: the place under a tap on Home's map. The shops and restaurants on the map are pictures
// (map tiles), so a tap asks OpenStreetMap (Overpass, free) which named place is at that point; the walk there is
// then worked out as for a place typed into Ask Beacon. Only the tapped point is sent. Tested in TapPlaceTest.

// One thing OpenStreetMap has near the tap: a point (lat/lon) or a building or area (its center).
@Serializable data class TapPoint(val lat: Double, val lon: Double)
@Serializable data class TapElement(val lat: Double? = null, val lon: Double? = null, val center: TapPoint? = null, val tags: Map<String, String> = emptyMap()) {
    val at: GeoPoint? get() = if (lat != null && lon != null) GeoPoint(lat, lon) else center?.let { GeoPoint(it.lat, it.lon) }
}
@Serializable private data class TapReply(val elements: List<TapElement> = emptyList(), val remark: String? = null)

object TapPlace {
    const val MIN_ZOOM = 16.0 // from here in, the names of places are readable on the map
    const val RADIUS_M = 25   // how far from the tap a place may be

    // What counts as a place to walk to: a business or a point of interest.
    val KINDS = listOf("amenity", "shop", "tourism", "leisure", "office", "public_transport")

    private val json = Json { ignoreUnknownKeys = true }

    // May a tap at this zoom look a place up? Zoomed out, the places can't be read, so a tap means nothing.
    fun readable(zoom: Double) = zoom >= MIN_ZOOM

    // The OpenStreetMap (Overpass) question: every named business or point of interest within 25 m of the tap.
    // `out center` gives one point even for buildings.
    fun query(at: GeoPoint): String {
        val around = String.format(Locale.US, "(around:%d,%.6f,%.6f)", RADIUS_M, at.lat, at.lng)
        return "[out:json][timeout:15];(" +
            "nwr$around[\"name\"][~\"^(${KINDS.joinToString("|")})$\"~\".\"];" +
            "nwr$around[\"name\"][\"railway\"=\"station\"];" +
            ");out center tags 40;"
    }

    // The answer as places, or null when it isn't one (a server that ran out of time says so in "remark").
    @OptIn(ExperimentalSerializationApi::class)
    fun read(answer: InputStream): List<TapElement>? {
        val reply = runCatching { json.decodeFromStream<TapReply>(answer) }.getOrNull() ?: return null
        return reply.elements.takeIf { it.isNotEmpty() || reply.remark == null }
    }

    // The named place nearest to the tap, at its own spot on the map; null when there is none.
    fun nearest(elements: List<TapElement>, tap: GeoPoint): FoundPlace? =
        elements.mapNotNull { e ->
            val name = e.tags["name"]?.trim().orEmpty()
            val at = e.at
            if (name.isEmpty() || at == null || !isPlace(e.tags)) null else FoundPlace(name, at)
        }.minByOrNull { tap.metersTo(it.at) }

    private fun isPlace(tags: Map<String, String>) = KINDS.any { !tags[it].isNullOrBlank() } || tags["railway"] == "station"
}
