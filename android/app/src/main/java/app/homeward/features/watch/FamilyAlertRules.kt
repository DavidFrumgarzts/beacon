package app.homeward.features.watch

import app.homeward.device.GeoPoint
import app.homeward.features.safetymap.ZoneChecker
import app.homeward.features.safetypack.SafetyZone
import app.homeward.features.safetypack.ZoneLevel

// PURE LOGIC: when Beacon alerts her people by itself (no tap): every red area she walks into, at any hour, and
// every stop of 5 minutes away from where she's staying. A walk not finished in time is RouteWatch. The same rules
// as the iPhone (ios/Beacon/Logic/FamilyAnswers.swift) and the website (web/js/alerts.js).
// Tested in FamilyAlertRulesTest.

// One point of where she's been, in memory only.
data class TrailPoint(val at: GeoPoint, val t: Long)

object FamilyAlertRules {
    private const val DAY = 24 * 60 * 60_000L

    // GPS wobbles at an area's edge: going out and in again within 5 minutes is still the same visit.
    const val SAME_VISIT = 5 * 60_000L

    // She has moved on when she is this far from where the last "hasn't moved" alert went: a new stop counts.
    const val NEW_STOP_M = 60.0

    // Every red area, at any hour. The banner and the buzz on Home keep to each area's own hours.
    fun alertZones(zones: List<SafetyZone>): List<SafetyZone> =
        zones.filter { it.level == ZoneLevel.Avoid }.map { it.copy(riskyFromHour = 0, riskyToHour = 24) }

    // A point every 2 minutes or every 30 m, kept for 24 hours.
    fun record(at: GeoPoint, trail: List<TrailPoint>, now: Long): List<TrailPoint> {
        val last = trail.lastOrNull()
        if (last != null && now - last.t < 120_000 && last.at.metersTo(at) < 30) return trail
        return trail.filter { now - it.t < DAY } + TrailPoint(at, now)
    }

    // `inside` = the areas she is in now; `alert` = the ones she walked into since the last fix. Areas with the same
    // name are one area. `lastAlerted` = when each name last alerted, as it must be kept.
    data class Danger(val inside: Set<String>, val alert: List<String>, val lastAlerted: Map<String, Long>)

    fun danger(at: GeoPoint, zones: List<SafetyZone>, wasInside: Set<String>, lastAlerted: Map<String, Long>, now: Long): Danger {
        val inside = zones.filter { ZoneChecker.isInside(at, it.polygon) }.map { it.name }.toSet()
        val alert = (inside - wasInside).filter { name -> lastAlerted[name].let { it == null || now - it >= SAME_VISIT } }
        return Danger(inside, alert, lastAlerted + alert.associateWith { now })
    }

    // Minutes she has stayed within radiusM of her last saved position. 0 when that position is older than
    // 4 minutes (the GPS stopped), so a phone left in a bag doesn't look like her standing still.
    fun stoppedMinutes(trail: List<TrailPoint>, now: Long, radiusM: Double = 40.0): Int {
        val last = trail.lastOrNull()?.takeIf { now - it.t <= 4 * 60_000 } ?: return 0
        var since = last.t
        for (p in trail.dropLast(1).asReversed()) {
            // Farther away, or a gap of 5 minutes with no position (she may have left and come back): not this stop.
            if (p.at.metersTo(last.at) > radiusM || since - p.t > 5 * 60_000) break
            since = p.t
        }
        return ((now - since) / 60_000).toInt()
    }

    // Once per stop, anywhere but within 100 m of where she's staying.
    fun shouldAlertStill(at: GeoPoint, home: GeoPoint?, minutes: Int, alertedThisStop: Boolean): Boolean =
        !alertedThisStop && minutes >= 5 && (home == null || at.metersTo(home) > 100)
}
