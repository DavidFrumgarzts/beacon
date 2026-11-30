package app.homeward.features.watch

import app.homeward.device.GeoPoint

// PURE LOGIC: the walk Beacon is showing, and whether she is late. The time starts when the route is shown, but it
// only counts once she has walked 50 m: looking at a route alerts nobody. Closing the route or arriving ends it.
// The same rules as the iPhone's RouteWatch. Tested in RouteWatchTest.
class RouteWatch(val id: Int, val name: String, private val to: GeoPoint, minutes: Int, startedAt: Long) {
    // Her first fix after the route was shown. Not the last known place: that can be hours old and far away,
    // which would look like a walk she never took.
    private var from: GeoPoint? = null
    private var walking = false
    private var done = false

    fun onFix(at: GeoPoint, accuracyMeters: Float?) {
        if (done) return
        val start = from ?: at.also { from = it }
        if (at.metersTo(start) >= STARTED_M) walking = true
        if (at.metersTo(to) < ARRIVED_M && (accuracyMeters ?: 0f) <= ARRIVED_M) done = true
    }

    // When the planned time plus 5 minutes is over.
    val deadline = startedAt + (minutes + GRACE_MINUTES) * 60_000L

    // True once, when the planned time plus 5 minutes has passed and she hasn't arrived.
    fun becameLate(now: Long): Boolean {
        if (!walking || done || now < deadline) return false
        done = true
        return true
    }

    companion object {
        const val GRACE_MINUTES = 5
        const val STARTED_M = 50.0
        const val ARRIVED_M = 100.0
    }
}
