package app.homeward.features.walkroute

import app.homeward.app.AppServices
import app.homeward.device.GeoPoint
import app.homeward.features.osmplaces.OsmPlacesFetcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

// Saves the streets around her and around where she's staying, so routes work with no connection. One download at a
// time; after a failed one it waits 3 minutes (the map servers are free and often busy). Only the box is sent.
object StreetSaver {
    private var saving = false
    private var failedAt: Long? = null

    // Called from the main thread while Home is open and online.
    suspend fun saveIfNeeded(here: GeoPoint, home: GeoPoint?) {
        val now = System.currentTimeMillis()
        if (saving || failedAt?.let { now - it < SavedStreets.WAIT_AFTER_FAIL } == true) return
        saving = true
        try {
            val places = listOfNotNull(here, home)
            val place = SavedStreets.needed(places, AppServices.streets.areas(), now) ?: return
            for (radius in SavedStreets.RADII) {
                val box = SavedStreets.box(place, radius)
                val ways = withContext(Dispatchers.IO) { OsmPlacesFetcher.askInTurn(WalkRouter.query(box)) { answer -> WalkRouter.read(answer)?.takeIf { it.isNotEmpty() } } } ?: continue
                if (AppServices.streets.save(ways, box, System.currentTimeMillis(), places)) return
            }
            failedAt = System.currentTimeMillis()
        } finally { saving = false }
    }
}
