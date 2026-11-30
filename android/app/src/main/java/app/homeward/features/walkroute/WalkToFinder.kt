package app.homeward.features.walkroute

import android.util.Log
import app.homeward.device.GeoPoint
import app.homeward.device.MapSearch
import app.homeward.features.osmplaces.OsmPlacesFetcher
import app.homeward.features.safetypack.SafetyPack
import app.homeward.features.safetypack.ZoneLevel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL

// NO AI, needs a connection: finds the place she typed into Ask Beacon (or tapped on Home's map) and works out the walk there.
// 1. The place: OpenStreetMap's search (Nominatim, device/MapSearch.kt), near where she is. The words she typed and
//    the box around her are sent.
// 2. The quick walk: OpenStreetMap's routing server (QuickWalk, about a second). Where she is and the place are sent.
//    Used as it is when its line touches no red area of the saved pack (checked on the phone).
// 3. Otherwise (it touches one, or the server gave no route): the streets between her and the place from
//    OpenStreetMap (Overpass, osmplaces/OsmPlacesFetcher.kt; only the box is sent), and the route worked out on the
//    phone (WalkRouter), around the red areas. This takes 20-40 seconds.
// The result is kept only while the app is open, for Home's map. Never throws.
object WalkToFinder {
    private const val TAG = "WalkToFinder"

    // The last walk Ask Beacon worked out, for Home's map.
    var last: WalkWay? = null
        private set

    // The place near her. quiet = the words only might be a place: look only in the box around her.
    suspend fun place(typed: String, here: GeoPoint, city: String, quiet: Boolean): FoundPlace? = withContext(Dispatchers.IO) {
        fun search(words: String, nearOnly: Boolean) =
            runCatching { WalkTo.parsePlace(MapSearch.search(words, near = here, nearOnly = nearOnly), typed) }.onFailure { Log.w(TAG, "Place search failed: ${it.message}") }.getOrNull()
        search(typed, nearOnly = true) ?: if (quiet) null else search(if (city.isBlank()) typed else "$typed, $city", nearOnly = false)
    }

    // The named place under a tap on Home's map (TapPlace: Overpass, only the tapped point is sent), or null when
    // there is none there or the map servers didn't answer.
    suspend fun placeAt(tap: GeoPoint): FoundPlace? = withContext(Dispatchers.IO) {
        OsmPlacesFetcher.ask(TapPlace.query(tap)) { TapPlace.read(it) }?.let { TapPlace.nearest(it, tap) }
    }

    // The walk to a place whose name and spot are already known (tapped on Home's map, or a place to get help):
    // no name lookup. Returns null when it worked (the walk is in `last`), or the sentence to say when it didn't.
    suspend fun walkTo(from: GeoPoint, place: FoundPlace, pack: SafetyPack): String? {
        val far = from.metersTo(place.at).toInt()
        if (far > WalkTo.MAX_WALK_M) return WalkTo.tooFar(place, far)
        return route(from, place, pack)
    }

    // Works out the walk and keeps it for the map. Returns null when it worked, or the sentence to say when it didn't.
    suspend fun route(from: GeoPoint, place: FoundPlace, pack: SafetyPack): String? = withContext(Dispatchers.Default) {
        val avoid = (pack.zones + app.homeward.app.AppServices.hereAreas.zonesNear(from)).filter { it.level == ZoneLevel.Avoid }.map { it.polygon }
        val quick = withContext(Dispatchers.IO) { quickWalk(from, place.at) }
        if (quick != null && !QuickWalk.touches(quick.path, avoid)) {
            last = WalkWay(place, quick, null, quick = true)
            return@withContext null
        }
        val ways = withContext(Dispatchers.IO) { OsmPlacesFetcher.ask(WalkRouter.query(WalkRouter.box(from, place.at))) { WalkRouter.read(it) } }
            ?: return@withContext WalkTo.SERVERS_BUSY
        val found = runCatching {
            WalkRouter.between(WalkRouter.graph(ways, avoid), from, place.at)
        }.onFailure { Log.w(TAG, "Route failed: ${it.message}") }.getOrNull() ?: return@withContext WalkTo.noRoute(place)
        last = WalkWay(place, found.first, found.second)
        null
    }

    // Blocking: run on Dispatchers.IO. The routing server's walk, or null when it gave none (offline, busy, slow).
    private fun quickWalk(from: GeoPoint, to: GeoPoint): WalkRoute? = runCatching {
        val conn = URL(QuickWalk.url(from, to)).openConnection() as HttpURLConnection
        conn.connectTimeout = 8_000
        conn.readTimeout = 8_000
        conn.setRequestProperty("User-Agent", "Beacon") // as for the place search (device/MapSearch.kt)
        try {
            check(conn.responseCode == 200) { "HTTP ${conn.responseCode}" }
            conn.inputStream.use { QuickWalk.read(it) }
        } finally { conn.disconnect() }
    }.onFailure { Log.w(TAG, "Quick walk failed: ${it.message}") }.getOrNull()
}
