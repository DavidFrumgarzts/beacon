package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.incident.contracts.LocationFix
import app.homeward.features.walkroute.NavProgress
import app.homeward.features.walkroute.NavProgress.Status
import org.junit.Assert.*
import org.junit.Test

// What the walking view says, and when she has arrived.
class NavProgressTest {
    // East 222 m, then north 222 m (on the equator, 0.001 degrees is 111 m).
    private val line = listOf(GeoPoint(0.0, 0.0), GeoPoint(0.0, 0.002), GeoPoint(0.002, 0.002))
    private fun status(at: GeoPoint, accuracy: Float? = 10f, age: Long = 0, allowed: Boolean = true, arrived: Boolean = false) =
        NavProgress.status(LocationFix(at, 100_000 - age, accuracy), line, 100_000, allowed, arrived)

    @Test fun whatIsLeftIsMeasuredAlongTheLine() {
        assertEquals(444.8, NavProgress.spot(line, line.first())!!.left, 1.0)
        assertEquals(0.0, NavProgress.spot(line, line.last())!!.left, 0.1)
        val south = NavProgress.spot(line, GeoPoint(-0.001, 0.001))!! // halfway along the first street, 111 m away from it
        assertEquals(333.6, south.left, 1.0); assertEquals(111.2, south.off, 1.0)
        assertNull(NavProgress.spot(emptyList(), line.first()))
    }

    @Test fun whereTheLinePassesTwiceTheFirstTimeCounts() {
        val thereAndBack = listOf(GeoPoint(0.0, 0.0), GeoPoint(0.0, 0.002), GeoPoint(0.0, 0.0))
        assertEquals(333.6, NavProgress.spot(thereAndBack, GeoPoint(0.0, 0.001))!!.left, 1.0)
    }

    @Test fun distanceAndMinutesOnlyWhenTheyAreKnown() {
        val going = status(line.first())
        assertEquals(Status.Going(440), going)
        assertEquals("440 m" to "6 min", going.distance to going.minutes)
        assertNull(going.message)
        assertEquals(1, NavProgress.minutes(10)) // never "0 min"
        assertEquals("You're off the blue line.", status(GeoPoint(-0.001, 0.001)).message)
        assertEquals(Status.Finding, status(line.first(), accuracy = null))
        assertEquals(Status.Finding, status(line.first(), accuracy = 100f))
        assertEquals(Status.Finding, NavProgress.status(null, line, 0, allowed = true, arrived = false))
        assertEquals(Status.Lost, status(line.first(), age = 60_001))
        assertEquals(Status.LocationOff, status(line.first(), allowed = false))
        assertEquals(Status.Arrived, status(line.first(), age = 60_001, arrived = true))
        assertNull(status(GeoPoint(-0.001, 0.001)).distance)
    }

    @Test fun arrivedNeedsAGoodReadingWithin60Metres() {
        val to = line.last()
        val near = GeoPoint(0.0025, 0.002) // 56 m away
        assertTrue(NavProgress.arrived(to, near, 10f))
        assertFalse(NavProgress.arrived(to, near, 200f))
        assertFalse(NavProgress.arrived(to, near, null)) // nobody knows how exact it is
        assertFalse(NavProgress.arrived(to, GeoPoint(0.0026, 0.002), 10f)) // 67 m
    }

    @Test fun theScreenStaysOnFor20MinutesPastThePlannedTimeAtMost() {
        assertEquals(30 * 60_000L, NavProgress.screenOnFor(startedAt = 0, minutes = 10, now = 0))
        assertEquals(0L, NavProgress.screenOnFor(startedAt = 0, minutes = 10, now = 31 * 60_000L))
    }
}
