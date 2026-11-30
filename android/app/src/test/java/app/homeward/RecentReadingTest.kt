package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.device.RecentReading
import app.homeward.features.incident.contracts.LocationFix
import org.junit.Assert.*
import org.junit.Test

// The walk home starts from a new, good enough reading, or not at all.
class RecentReadingTest {
    private val min = 60_000L
    private fun reading(lat: Double, age: Long, accuracy: Float?) = RecentReading.Reading(LocationFix(GeoPoint(lat, 0.0), 0, accuracy), age)

    @Test fun anOldReadingIsNotWhereSheIsNow() {
        assertNull(RecentReading.pick(emptyList()))
        assertNull(RecentReading.pick(listOf(reading(1.0, 5 * 60 * min, 5f), reading(2.0, 2 * min + 1, 5f))))
        assertEquals(1.0, RecentReading.pick(listOf(reading(1.0, 2 * min, 5f)))!!.point.lat, 0.0)
    }

    @Test fun theMostExactNewReadingCounts() {
        val gps = reading(1.0, min, 8f)
        assertEquals(1.0, RecentReading.pick(listOf(reading(2.0, 0, 150f), gps))!!.point.lat, 0.0)
        assertEquals(2.0, RecentReading.pick(listOf(reading(1.0, 10 * min, 5f), reading(2.0, 0, 150f)))!!.point.lat, 0.0)
    }

    @Test fun aVeryRoughReadingIsNotEnough() {
        assertNull(RecentReading.pick(listOf(reading(1.0, 0, 1_500f))))
    }
}
