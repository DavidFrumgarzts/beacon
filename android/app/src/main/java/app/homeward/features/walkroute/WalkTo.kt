package app.homeward.features.walkroute

import app.homeward.device.GeoPoint
import app.homeward.features.home.NearbyFeed
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import java.text.Normalizer

// PURE LOGIC, no AI: a place she typed into Ask Beacon and the walk there, with the words Ask Beacon and Home say.
// The same words as the iPhone app (Logic/Destination.swift). Tested in WalkRouterTest.

// A place found on the map.
data class FoundPlace(val name: String, val at: GeoPoint)

// The walk to it from where she was when she asked: around the areas to avoid, and the shortest way to compare.
// quick = the routing server's walk (QuickWalk), used as it is because it touches no area to avoid: Beacon's own
// router didn't run, so there is no shortest way to compare. from = where she was: the line drawn and checked
// starts there and ends at the place itself, not at the nearest corners.
data class WalkWay(val to: FoundPlace, val route: WalkRoute, val fastest: WalkRoute?, val quick: Boolean = false, val from: GeoPoint? = null) {
    val line: List<GeoPoint> get() = WalkTo.line(from, route.path, to)
    val shortestLine: List<GeoPoint>? get() = fastest?.takeIf { showShortest }?.let { WalkTo.line(from, it.path, to) }

    // The grey dashed line is drawn only when the two ways differ.
    val showShortest: Boolean get() = fastest != null && route.metres > fastest.metres
}

object WalkTo {
    const val MAX_WALK_M = 8000 // farther than this in a straight line is not a walk

    const val NO_LOCATION = "Turn on location first, so Beacon knows where the route starts."
    const val OFFLINE = "Beacon can't look up new places without internet. Tap Home, or a place in Help."
    const val NOT_SAVED = "The streets for this walk aren't saved yet. With internet, Beacon saves the streets around you and where you're staying by itself."
    const val SERVERS_BUSY = "The map servers are busy. Try again in a minute."

    // On the card under "No way around it", always in view.
    const val DANGER_ADVICE = "Stay on the main road and keep your phone ready."

    // No street data came. "Offline" is only a hint, but then saved streets are what is missing.
    fun noStreets(online: Boolean) = if (online) SERVERS_BUSY else NOT_SAVED

    // Which saved place she means by name (no connection): the same name, or one containing what she typed.
    fun savedMatch(typed: String, places: List<FoundPlace>): FoundPlace? {
        fun plain(s: String) = Normalizer.normalize(s, Normalizer.Form.NFD).replace(Regex("\\p{Mn}+"), "").lowercase().trim()
        val t = plain(typed)
        if (t.isEmpty()) return null
        return places.firstOrNull { plain(it.name) == t } ?: places.firstOrNull { t.length >= 4 && t in plain(it.name) }
    }

    fun finding(typed: String) = "Finding $typed…"
    fun notFound(typed: String) = "I couldn't find \"$typed\" on the map. Try the full address with the city."
    fun tooFar(place: FoundPlace, metres: Int) = "${place.name} is ${NearbyFeed.distance(metres)} away, too far for a walking route. Beacon's routes are for walking."
    fun workingOut(place: FoundPlace) = "Working out the way to ${place.name}, around the areas to avoid…"
    fun noRoute(place: FoundPlace) = "I couldn't find a walking route to ${place.name}."

    // Where she was, the streets, and the place itself.
    fun line(from: GeoPoint?, path: List<GeoPoint>, to: FoundPlace): List<GeoPoint> = listOfNotNull(from) + path + to.at

    // The first result of the OpenStreetMap search (Nominatim, jsonv2), or null when nothing was found.
    // A result with no name of its own (a house number) keeps the words she typed.
    fun parsePlace(json: String, typed: String): FoundPlace? = runCatching {
        val hit = Json.parseToJsonElement(json).jsonArray.firstOrNull()?.jsonObject ?: return null
        fun JsonObject.text(key: String) = (this[key] as? JsonPrimitive)?.contentOrNull
        FoundPlace(hit.text("name")?.takeIf { it.isNotBlank() } ?: typed, GeoPoint(hit.text("lat")!!.toDouble(), hit.text("lon")!!.toDouble()))
    }.getOrNull()

    // "2.9 km · 36 min", never "0 min".
    fun text(metres: Int, minutes: Int) = "${NearbyFeed.distance(metres)} · ${minutes.coerceAtLeast(1)} min"
    fun text(way: WalkWay) = text(way.route.metres, way.route.minutes)

    // What she must know about this walk, on the card and while she follows it. `avoid` = the areas to avoid known
    // now (each [[lat, lng], ...]), so an area found after the route was worked out counts too. Empty = nothing
    // known, which is not a promise that the walk is safe, so nothing is said then.
    fun warnings(way: WalkWay, avoid: List<List<List<Double>>>): List<String> = listOfNotNull(
        when {
            way.route.dangerMetres > 0 -> "No way around it: ${NearbyFeed.distance(way.route.dangerMetres)} through an area to avoid."
            QuickWalk.touches(way.line, avoid) -> "This route goes through an area to avoid."
            else -> null
        },
        "${way.to.name} itself is inside an area to avoid.".takeIf { avoid.any { WalkRouter.inside(way.to.at, it) } },
    )
}
