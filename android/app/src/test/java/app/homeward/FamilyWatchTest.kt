package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.incident.contracts.LocationFix
import app.homeward.features.safetypack.SafetyZone
import app.homeward.features.safetypack.ZoneLevel
import app.homeward.features.sos.sending.AlertKind
import app.homeward.features.walkroute.CurrentWalk
import app.homeward.features.walkroute.FoundPlace
import app.homeward.features.walkroute.WalkRoute
import app.homeward.features.walkroute.WalkWay
import app.homeward.features.watch.FamilyWatch
import app.homeward.features.watch.RouteWatch
import org.junit.Assert.*
import org.junit.Test

// The automatic alerts put together, fix by fix.
class FamilyWatchTest {
    private val min = 60_000L
    private val sent = mutableListOf<FamilyWatch.Found>()
    private var people = true
    private val watch = FamilyWatch({ people }, { sent += it }).apply { opened(0) }
    private fun at(lng: Double) = GeoPoint(0.0, lng)
    private fun fix(lng: Double, now: Long, accuracy: Float? = 10f, zones: List<SafetyZone> = emptyList(), home: GeoPoint? = null) =
        watch.onFix(LocationFix(at(lng), now, accuracy), zones, home, now)

    // A walk of 10 minutes to a place 0.01 degrees east (1.1 km).
    private val way = WalkWay(FoundPlace("Navy Pier", at(0.01)), WalkRoute(listOf(at(0.0), at(0.01)), 800, 10, 0), null)
    private val walk = CurrentWalk.State(way, id = 1)

    @Test fun walkingIntoARedAreaAlertsOnce() {
        val red = listOf(SafetyZone("Rua A", ZoneLevel.Avoid, listOf(listOf(-0.001, 0.001), listOf(-0.001, 0.003), listOf(0.001, 0.003), listOf(0.001, 0.001)), 0, 24, emptyList()))
        fix(0.0, 0, zones = red)
        assertTrue(sent.isEmpty())
        fix(0.002, min, zones = red); fix(0.0021, 2 * min, zones = red)
        assertEquals(listOf(FamilyWatch.Found(AlertKind.Danger, at(0.002), place = "Rua A")), sent)
    }

    @Test fun aStopAlertsOnceAndAgainOnlyAfterSheMovedOn() {
        for (m in 0L..20) fix(0.0, m * min)
        assertEquals(listOf(AlertKind.Still), sent.map { it.kind })
        assertEquals(5, sent[0].minutes)
        for (m in 21L..30) fix(0.001, m * min) // 111 m on
        assertEquals(2, sent.size)
    }

    @Test fun aStopWhereSheIsStayingOrWithNobodyAddedAlertsNobody() {
        for (m in 0L..20) fix(0.0, m * min, home = at(0.0005))
        people = false
        for (m in 21L..40) fix(0.005, m * min)
        assertTrue(sent.isEmpty())
    }

    @Test fun lateAfterThePlannedTimePlus5MinutesOnceSheHasWalked50Metres() {
        watch.onWalk(walk, 0)
        fix(0.0, 0); fix(0.0005, min)
        watch.checkLate(15 * min - 1)
        assertTrue(sent.isEmpty())
        watch.checkLate(15 * min); watch.checkLate(20 * min)
        assertEquals(listOf(FamilyWatch.Found(AlertKind.Late, at(0.0005), place = "Navy Pier")), sent)
    }

    @Test fun lookingAtARouteArrivingOrClosingItAlertsNobody() {
        watch.onWalk(walk, 0)
        fix(0.0, 0); fix(0.0004, min) // 44 m: not walking yet
        watch.checkLate(30 * min)
        watch.onWalk(CurrentWalk.State(id = 1), 31 * min); fix(0.005, 31 * min) // closed, then she walked on
        watch.checkLate(60 * min)
        watch.onWalk(CurrentWalk.State(way, id = 2), 60 * min)
        fix(0.0, 60 * min); fix(0.0095, 65 * min) // 56 m from the place
        watch.checkLate(90 * min)
        assertEquals(emptyList<AlertKind>(), sent.map { it.kind })
    }

    @Test fun navigateAndBackToTheCardNeverRestartTheClock() {
        watch.onWalk(walk, 0)
        fix(0.0, 0); fix(0.001, min)
        watch.onWalk(walk.copy(navigating = true), 10 * min); watch.onWalk(walk, 14 * min)
        watch.checkLate(15 * min)
        assertEquals(listOf(AlertKind.Late), sent.map { it.kind })
    }

    // In the background there is no GPS: she may have arrived unseen.
    @Test fun neverLateWhileClosedAndItsFirstNewPositionComesFirst() {
        watch.onWalk(walk, 0)
        fix(0.0, 0); fix(0.001, min)
        watch.closed()
        watch.checkLate(20 * min)
        watch.opened(21 * min)
        watch.checkLate(21 * min + 30_000)
        assertTrue(sent.isEmpty())
        fix(0.01, 21 * min + 40_000) // she is there
        watch.checkLate(30 * min)
        assertTrue(sent.isEmpty())
    }

    // Her time was not up yet when Beacon opened again, and it stayed open.
    @Test fun withNoNewPositionForAMinuteAfterOpeningInTimeSheIsLate() {
        watch.onWalk(walk, 0)
        fix(0.0, 0); fix(0.001, min)
        watch.closed(); watch.opened(14 * min + 30_000)
        watch.checkLate(15 * min)
        assertTrue(sent.isEmpty())
        watch.checkLate(15 * min + 30_000)
        assertEquals(listOf(AlertKind.Late), sent.map { it.kind })
    }

    @Test fun reopenedAfterHerTimeARoughReadingWaitsForAGoodOneAtThePlace() {
        watch.onWalk(walk, 0)
        fix(0.0, 0); fix(0.001, min)
        watch.closed(); watch.opened(21 * min)
        fix(0.01, 21 * min + 5_000, accuracy = 120f)
        watch.checkLate(23 * min)
        assertTrue(sent.isEmpty())
        fix(0.01, 23 * min + 5_000)
        watch.checkLate(40 * min)
        assertTrue(sent.isEmpty())
    }

    @Test fun reopenedAfterHerTimeOnlyAGoodReadingAwayFromThePlaceSaysLate() {
        watch.onWalk(walk, 0)
        fix(0.0, 0); fix(0.001, min)
        watch.closed(); watch.opened(21 * min)
        watch.checkLate(23 * min) // no reading at all: she may be there
        assertTrue(sent.isEmpty())
        fix(0.003, 24 * min)
        assertEquals(listOf(FamilyWatch.Found(AlertKind.Late, at(0.003), place = "Navy Pier")), sent)
    }

    @Test fun losingGpsWhileBeaconStaysOpenNeverStopsLate() {
        watch.onWalk(walk, 0)
        fix(0.0, 0); fix(0.001, min); fix(0.001, 2 * min, accuracy = 150f)
        watch.checkLate(15 * min)
        assertEquals(listOf(AlertKind.Late), sent.map { it.kind })
    }

    @Test fun aPoorReadingNearThePlaceIsNotArriving() {
        val route = RouteWatch(1, "Navy Pier", at(0.01), 10, 0)
        route.onFix(at(0.0), 10f); route.onFix(at(0.01), 150f)
        assertTrue(route.becameLate(15 * min)); assertFalse(route.becameLate(16 * min))
    }
}
