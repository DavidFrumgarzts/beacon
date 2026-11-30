package app.homeward.device

import app.homeward.features.incident.contracts.LocationFix

// PURE LOGIC: which reading says where she is now, for the walk home. Android keeps the last one for hours, and its
// network reading can be new but a kilometre off. null = not known. Tested in RecentReadingTest.
object RecentReading {
    const val MAX_AGE_MILLIS = 2 * 60_000L
    const val MAX_ROUGH_M = 200f

    data class Reading(val fix: LocationFix, val ageMillis: Long)

    // The most exact of the new ones, so a rough network reading never takes the place of a new GPS one.
    fun pick(readings: List<Reading>): LocationFix? = readings
        .filter { it.ageMillis <= MAX_AGE_MILLIS && (it.fix.accuracyMeters ?: MAX_ROUGH_M) <= MAX_ROUGH_M }
        .minByOrNull { it.fix.accuracyMeters ?: MAX_ROUGH_M }?.fix
}
