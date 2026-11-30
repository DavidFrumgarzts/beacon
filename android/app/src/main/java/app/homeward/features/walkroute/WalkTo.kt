package app.homeward.features.walkroute

import app.homeward.device.GeoPoint
import app.homeward.features.home.NearbyFeed
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject

// PURE LOGIC, no AI: a place she typed into Ask Beacon and the walk there, with the words Ask Beacon and Home say.
// Same wording as the website (web/live/js/app.js: goTo, wayText and the route card). Tested in WalkRouterTest.

// A place found on the map.
data class FoundPlace(val name: String, val at: GeoPoint)

// The walk to it from where she was when she asked: around the areas to avoid, and the shortest way to compare.
// quick = the routing server's walk (QuickWalk), used as it is because it touches no area to avoid: Beacon's own
// router didn't run, so nothing is said about busy or lit streets and there is no shortest way to compare.
data class WalkWay(val to: FoundPlace, val route: WalkRoute, val fastest: WalkRoute?, val quick: Boolean = false) {
    // The grey dashed line is drawn (and explained) only when the two ways differ.
    val showShortest: Boolean get() = fastest != null && route.metres > fastest.metres
}

object WalkTo {
    const val MAX_WALK_M = 8000 // farther than this in a straight line is not a walk

    const val NO_LOCATION = "Turn on location first, so Beacon knows where the route starts."
    const val NO_CONNECTION = "Beacon needs a connection to find a new route."
    const val SERVERS_BUSY = "The map servers are busy. Try again in a minute."
    const val LINES = "Blue: around the red areas. Grey dashes: the shortest way."

    fun finding(typed: String) = "Finding $typed…"
    fun notFound(typed: String) = "I couldn't find \"$typed\" on the map. Try the full address with the city."
    fun tooFar(place: FoundPlace, metres: Int) = "${place.name} is ${NearbyFeed.distance(metres)} away, too far for a walking route. Beacon's routes are for walking."
    fun workingOut(place: FoundPlace) = "Working out the way to ${place.name}, around the areas to avoid…"
    fun noRoute(place: FoundPlace) = "I couldn't find a walking route to ${place.name}."
    fun cardTitle(way: WalkWay) = "Walk to ${way.to.name}"

    // The first result of the OpenStreetMap search (Nominatim, jsonv2), or null when nothing was found.
    // A result with no name of its own (a house number) keeps the words she typed.
    fun parsePlace(json: String, typed: String): FoundPlace? = runCatching {
        val hit = Json.parseToJsonElement(json).jsonArray.firstOrNull()?.jsonObject ?: return null
        fun JsonObject.text(key: String) = (this[key] as? JsonPrimitive)?.contentOrNull
        FoundPlace(hit.text("name")?.takeIf { it.isNotBlank() } ?: typed, GeoPoint(hit.text("lat")!!.toDouble(), hit.text("lon")!!.toDouble()))
    }.getOrNull()

    // The walk as words: "2.9 km · 36 min on busy, lit streets." Says so plainly when it has to cross an area to avoid.
    // A quick walk: "2.9 km · 36 min. No areas to avoid on the way." (only what was checked).
    fun text(way: WalkWay): String {
        val r = way.route
        if (way.quick) return "${NearbyFeed.distance(r.metres)} · ${r.minutes} min. No areas to avoid on the way."
        val f = way.fastest
        if (r.dangerMetres > 0) return "${NearbyFeed.distance(r.metres)} · ${r.minutes} min. There's no way around it: this route goes through an area to avoid for ${NearbyFeed.distance(r.dangerMetres)}. Stay on the main road and keep your phone ready."
        val extra = if (f != null && r.minutes > f.minutes) " ${r.minutes - f.minutes} min longer than the fastest way, and it stays on busier streets." else ""
        return "${NearbyFeed.distance(r.metres)} · ${r.minutes} min on busy, lit streets.$extra${if (f != null && f.dangerMetres > 0) " It goes around the areas to avoid." else ""}"
    }
}
