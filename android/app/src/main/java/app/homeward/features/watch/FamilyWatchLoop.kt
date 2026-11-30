package app.homeward.features.watch

import app.homeward.app.AppServices
import app.homeward.device.GeoPoint
import app.homeward.features.safetypack.SafetyZone
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// Runs the automatic alerts while Beacon is open (MainActivity starts it each time she comes back, and stops it when
// she leaves). The position is asked for every 5 seconds with no minimum distance: with one, Android sends nothing
// while she stands still, and a stop would never be seen. In the background it does nothing.
object FamilyWatchLoop {
    private const val KEEP = 60_000L // how long the red areas are reused: reading them takes a while
    private const val MOVED_M = 1_000.0

    private var zones = emptyList<SafetyZone>()
    private var zonesAt: Long? = null
    private var zonesFor: GeoPoint? = null

    suspend fun run() = coroutineScope {
        val watch = AppServices.familyWatch
        watch.opened(System.currentTimeMillis())
        try {
            launch { while (true) { delay(15_000); watch.checkLate(System.currentTimeMillis()) } }
            AppServices.locationUpdates.fixes(5_000L, 0f).collect { fix ->
                watch.onFix(fix, zonesNear(fix.point), AppServices.stay.place.value?.at, System.currentTimeMillis())
            }
        } finally { watch.closed() }
    }

    private suspend fun zonesNear(here: GeoPoint): List<SafetyZone> {
        val now = System.currentTimeMillis()
        val old = zonesAt.let { it == null || now - it !in 0..KEEP } || zonesFor?.let { it.metersTo(here) > MOVED_M } != false
        if (old) {
            zones = withContext(Dispatchers.IO) { FamilyAlertRules.alertZones(AppServices.packStore.load().zones + AppServices.hereAreas.zonesNear(here)) }
            zonesAt = now
            zonesFor = here
        }
        return zones
    }
}
