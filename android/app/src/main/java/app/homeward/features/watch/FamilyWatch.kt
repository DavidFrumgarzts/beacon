package app.homeward.features.watch

import app.homeward.device.GeoPoint
import app.homeward.features.incident.contracts.LocationFix
import app.homeward.features.safetypack.SafetyZone
import app.homeward.features.sos.sending.AlertKind
import app.homeward.features.walkroute.CurrentWalk

// PURE LOGIC: puts the automatic alert rules together (FamilyAlertRules, RouteWatch) and remembers where she has
// been, which areas she is in and her last stop, across screens and while Beacon is in the background.
// FamilyWatchLoop feeds it GPS while Beacon is open. Tested in FamilyWatchTest.
class FamilyWatch(
    private val hasPeople: () -> Boolean,
    private val send: (Found) -> Unit,   // checks Pause and the link, then queues the alert
) {
    data class Found(val kind: AlertKind, val at: GeoPoint?, val place: String? = null, val minutes: Int? = null)

    private var trail = emptyList<TrailPoint>()
    private var inside = emptySet<String>()
    private var lastAlerted = emptyMap<String, Long>()
    private var alertedStop: GeoPoint? = null   // where she was when the last "hasn't moved" alert went
    private var route: RouteWatch? = null
    private var lastSeen: GeoPoint? = null
    private var openedAt: Long? = null          // null while Beacon isn't open
    private var fixSinceOpened = false

    // The walk on the map. The same walk again (Navigate, back to the card) changes nothing, so the clock goes on.
    fun onWalk(walk: CurrentWalk.State, now: Long) {
        val way = walk.way
        if (way == null) route = null
        else if (route?.id != walk.id) route = RouteWatch(walk.id, way.to.name, way.to.at, way.route.minutes.coerceAtLeast(1), now)
    }

    fun opened(now: Long) { openedAt = now; fixSinceOpened = false }
    fun closed() { openedAt = null }

    // Every GPS fix while Beacon is open, also when she stands still.
    fun onFix(fix: LocationFix, zones: List<SafetyZone>, home: GeoPoint?, now: Long) {
        val at = fix.point
        // A rougher reading can't show that she has arrived (RouteWatch), so "late" waits for a better one.
        if ((fix.accuracyMeters ?: 0f) <= RouteWatch.ARRIVED_M) fixSinceOpened = true
        lastSeen = at
        trail = FamilyAlertRules.record(at, trail, now)
        if (hasPeople()) {
            val d = FamilyAlertRules.danger(at, zones, inside, lastAlerted, now)
            inside = d.inside
            lastAlerted = d.lastAlerted
            d.alert.forEach { send(Found(AlertKind.Danger, at, place = it)) }
            if (alertedStop?.let { it.metersTo(at) > FamilyAlertRules.NEW_STOP_M } == true) alertedStop = null
            val minutes = FamilyAlertRules.stoppedMinutes(trail, now)
            if (FamilyAlertRules.shouldAlertStill(at, home, minutes, alertedStop != null)) {
                alertedStop = at
                send(Found(AlertKind.Still, at, minutes = minutes))
            }
        }
        route?.onFix(at, fix.accuracyMeters)
        checkLate(now)
    }

    // Also asked every 15 seconds, so losing GPS doesn't stop the alert. Never while Beacon is closed: there is no
    // GPS then, so she may have arrived unseen. After it opens, a good new position comes first (or a minute without
    // one). If her time ran out while Beacon was closed, only a good new position can say she is late.
    fun checkLate(now: Long) {
        val since = openedAt ?: return
        val walk = route ?: return
        if (!fixSinceOpened && (since >= walk.deadline || now - since < WAIT_FOR_FIX)) return
        if (walk.becameLate(now) && hasPeople()) send(Found(AlertKind.Late, lastSeen, place = walk.name))
    }

    private companion object { const val WAIT_FOR_FIX = 60_000L }
}
