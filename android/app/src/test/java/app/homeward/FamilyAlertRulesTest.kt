package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.safetypack.SafetyZone
import app.homeward.features.safetypack.ZoneLevel
import app.homeward.features.watch.FamilyAlertRules
import app.homeward.features.watch.TrailPoint
import org.junit.Assert.*
import org.junit.Test

// When Beacon alerts her people by itself. The same rules as the iPhone's FamilyAlertRules.
class FamilyAlertRulesTest {
    private val min = 60_000L
    private fun zone(name: String, west: Double, level: ZoneLevel = ZoneLevel.Avoid) =
        SafetyZone(name, level, listOf(listOf(-0.001, west), listOf(-0.001, west + 0.002), listOf(0.001, west + 0.002), listOf(0.001, west)), 22, 5, emptyList())
    private fun at(lng: Double) = GeoPoint(0.0, lng)

    @Test fun onlyRedAreasAndAtAnyHour() {
        val zones = FamilyAlertRules.alertZones(listOf(zone("A", 0.0), zone("B", 0.0, ZoneLevel.Careful), zone("C", 0.0, ZoneLevel.Safer)))
        assertEquals(listOf("A"), zones.map { it.name })
        assertEquals(0 to 24, zones[0].riskyFromHour to zones[0].riskyToHour)
    }

    @Test fun oncePerVisitAndGoingOutAndInWithin5MinutesIsTheSameVisit() {
        val zones = listOf(zone("A", 0.0))
        val first = FamilyAlertRules.danger(at(0.001), zones, emptySet(), emptyMap(), 0)
        assertEquals(listOf("A"), first.alert)
        assertEquals(emptyList<String>(), FamilyAlertRules.danger(at(0.0011), zones, first.inside, first.lastAlerted, min).alert)
        val out = FamilyAlertRules.danger(at(0.01), zones, first.inside, first.lastAlerted, 2 * min)
        assertEquals(emptySet<String>(), out.inside)
        assertEquals(emptyList<String>(), FamilyAlertRules.danger(at(0.001), zones, out.inside, out.lastAlerted, 4 * min).alert)
        assertEquals(listOf("A"), FamilyAlertRules.danger(at(0.001), zones, out.inside, out.lastAlerted, 5 * min).alert)
    }

    @Test fun areasWithTheSameNameAreOneAndOthersEachAlert() {
        val zones = listOf(zone("Reports", 0.0), zone("Reports", 0.001), zone("B", 0.001))
        val both = FamilyAlertRules.danger(at(0.0015), zones, emptySet(), emptyMap(), 0)
        assertEquals(listOf("Reports", "B"), both.alert)
        // From one "Reports" into the other: still inside it.
        assertEquals(emptyList<String>(), FamilyAlertRules.danger(at(0.0025), zones, both.inside, both.lastAlerted, 10 * min).alert)
    }

    @Test fun theTrailKeepsAPointEvery2MinutesOr30Metres() {
        val one = FamilyAlertRules.record(at(0.0), emptyList(), 0)
        assertSame(one, FamilyAlertRules.record(at(0.0001), one, min)) // 11 m, 1 minute
        assertEquals(2, FamilyAlertRules.record(at(0.0003), one, min).size) // 33 m
        assertEquals(2, FamilyAlertRules.record(at(0.0), one, 2 * min).size)
        assertEquals(1, FamilyAlertRules.record(at(0.0), one, 24 * 60 * min).size) // a day old: gone
    }

    @Test fun aStopIs5MinutesWithin40Metres() {
        val trail = listOf(TrailPoint(at(0.01), 0), TrailPoint(at(0.0), 2 * min), TrailPoint(at(0.0001), 4 * min), TrailPoint(at(0.0), 6 * min))
        assertEquals(4, FamilyAlertRules.stoppedMinutes(trail, 6 * min))
        assertEquals(5, FamilyAlertRules.stoppedMinutes(trail, 7 * min))
        assertEquals(0, FamilyAlertRules.stoppedMinutes(trail, 11 * min)) // no position for 5 minutes: the GPS stopped
        assertEquals(0, FamilyAlertRules.stoppedMinutes(emptyList(), 0))
        // 6 minutes with no position in between: she may have left and come back.
        assertEquals(0, FamilyAlertRules.stoppedMinutes(listOf(TrailPoint(at(0.0), 0), TrailPoint(at(0.0), 6 * min)), 6 * min))
    }

    @Test fun aStopAlertsOnceAndNotWhereSheIsStaying() {
        assertTrue(FamilyAlertRules.shouldAlertStill(at(0.0), null, 5, false))
        assertFalse(FamilyAlertRules.shouldAlertStill(at(0.0), null, 4, false))
        assertFalse(FamilyAlertRules.shouldAlertStill(at(0.0), null, 9, true))
        assertFalse(FamilyAlertRules.shouldAlertStill(at(0.0), at(0.0008), 9, false)) // 89 m from home
        assertTrue(FamilyAlertRules.shouldAlertStill(at(0.0), at(0.001), 9, false))   // 111 m
    }
}
