package app.homeward.features.stay

import android.util.Log
import app.homeward.app.AppServices
import app.homeward.device.MapSearch
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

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
        return runCatching { AppServices.stay.save(place); StayResult.Saved }.getOrElse { Log.w(TAG, "Saving failed: ${it.message}"); StayResult.NotSaved }
    }
}
