package app.homeward.features.stay

import android.util.Log
import app.homeward.app.AppServices
import app.homeward.device.GeoPoint
import app.homeward.device.MapSearch
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL

// NO AI, needs a connection once: finds the address she typed on OpenStreetMap (only the address is sent)
// and saves it on the phone as the place she is staying. Never throws; says truthfully what happened.
object StayFinder {
    private const val TAG = "StayFinder"

    suspend fun save(address: String): StayResult {
        if (!AppServices.network.hasInternet()) return StayResult.NoConnection
        val answer = withContext(Dispatchers.IO) {
            runCatching { MapSearch.search(StayPlaces.typed(address)) }.onFailure { Log.w(TAG, "Address search failed: ${it.message}") }.getOrNull()
        } ?: return StayResult.NoConnection // the search couldn't be reached
        val place = StayPlaces.parse(answer, address, System.currentTimeMillis()) ?: return StayResult.NotFound
        return keep(place)
    }

    // A suggestion she tapped: its own point is saved, so it is never looked up again (and never lands elsewhere).
    fun keep(place: StayPlace): StayResult =
        runCatching { AppServices.stay.save(place); StayResult.Saved }.getOrElse { Log.w(TAG, "Saving failed: ${it.message}"); StayResult.NotSaved }

    // Suggestions for what she has typed so far (StaySuggest). None when it can't be reached: she can still save.
    suspend fun suggest(typed: String, near: GeoPoint?): List<StayPlace> = withContext(Dispatchers.IO) {
        runCatching {
            val conn = URL(StaySuggest.url(typed, near)).openConnection() as HttpURLConnection
            conn.connectTimeout = 5_000
            conn.readTimeout = 5_000
            conn.setRequestProperty("User-Agent", "Beacon")
            try {
                check(conn.responseCode == 200) { "HTTP ${conn.responseCode}" }
                StaySuggest.parse(conn.inputStream.bufferedReader().use { it.readText() }, System.currentTimeMillis())
            } finally { conn.disconnect() }
        }.getOrDefault(emptyList())
    }
}
