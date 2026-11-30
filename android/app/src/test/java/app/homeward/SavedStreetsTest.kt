package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.walkroute.FoundPlace
import app.homeward.features.walkroute.SavedStreets
import app.homeward.features.walkroute.StreetPoint
import app.homeward.features.walkroute.StreetStore
import app.homeward.features.walkroute.StreetWay
import app.homeward.features.walkroute.WalkTo
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test
import java.io.File

// Routes with no connection: the streets saved on the phone, around the red areas, and never a made-up route.
// The same cases as the iPhone's SavedStreetsTests.
class SavedStreetsTest {
    private val lat = 41.30
    private val lng = -72.93
    private fun at(row: Int, col: Int) = GeoPoint(lat + row * 0.001, lng + col * 0.001) // about 111 m by 84 m

    // A grid of streets: rows and columns from until to.
    private fun grid(from: Int = 0, to: Int = 11): List<StreetWay> {
        fun way(points: List<GeoPoint>) = StreetWay(mapOf("highway" to "residential", "surface" to "asphalt"), points.map { StreetPoint(it.lat, it.lng) })
        return (from until to).flatMap { i -> listOf(way((from until to).map { at(i, it) }), way((from until to).map { at(it, i) })) }
    }
    private fun folder() = File.createTempFile("streets", "").apply { delete(); deleteOnExit() }
    private fun StreetStore.put(ways: List<StreetWay>, middle: GeoPoint, radius: Double, now: Long, keep: List<GeoPoint> = emptyList()) =
        runBlocking { save(ways, SavedStreets.box(middle, radius), now, keep) }

    @Test fun aWalkFromFilesGoesAroundTheRedAreaWithNoNetwork() = runBlocking {
        val folder = folder()
        assertNull("nothing saved yet", StreetStore(folder).walk(at(5, 1), at(5, 9), emptyList()))
        assertTrue(StreetStore(folder).put(grid(), at(5, 5), 1000.0, 1))
        val straight = StreetStore(folder).walk(at(5, 1), at(5, 9), emptyList())!! // a new one, as after the app was closed
        assertEquals(0, straight.first.dangerMetres)
        val red = listOf(listOf(lat + 0.0045, lng + 0.0035), listOf(lat + 0.0045, lng + 0.0065), listOf(lat + 0.0055, lng + 0.0065), listOf(lat + 0.0055, lng + 0.0035))
        val around = StreetStore(folder).walk(at(5, 1), at(5, 9), listOf(red))!!
        assertEquals(0, around.first.dangerMetres)
        assertTrue(around.first.metres > straight.first.metres)
        assertTrue(around.second!!.dangerMetres > 0)
    }

    @Test fun noRouteIsMadeUpAcrossAGapOrOutsideTheSavedStreets() = runBlocking {
        val streets = StreetStore(folder())
        streets.put(grid(0, 6), at(3, 3), 500.0, 1)
        streets.put(grid(40, 46), at(43, 43), 500.0, 2)
        assertNull("two saved areas that don't touch", streets.walk(at(2, 2), at(43, 43), emptyList()))
        assertNull("the end isn't saved", streets.walk(at(2, 2), at(20, 20), emptyList()))
        assertNull("too far from any street", SavedStreets.walk(grid(0, 6), at(2, 2), at(9, 9), emptyList()))
    }

    @Test fun overlappingAreasJoinIntoOneWalk() = runBlocking {
        val streets = StreetStore(folder())
        streets.put(grid(0, 8), at(4, 4), 500.0, 1)
        streets.put(grid(6, 14), at(10, 10), 500.0, 2)
        assertTrue(streets.walk(at(2, 2), at(12, 12), emptyList())!!.first.metres > 1500)
    }

    @Test fun savesAroundHerAndWhereSheStaysAndAgainBeforeSheLeavesOrAfterAMonth() {
        val here = at(0, 0)
        val home = GeoPoint(41.40, -72.93)
        val area = SavedStreets.Area("a", SavedStreets.box(here, 2000.0), 0)
        assertEquals(here, SavedStreets.needed(listOf(here, home), emptyList(), 1))
        assertEquals(home, SavedStreets.needed(listOf(here, home), listOf(area), 1))
        assertNull(SavedStreets.needed(listOf(here), listOf(area), 1))
        assertNotNull("1.8 km away: near the edge", SavedStreets.needed(listOf(GeoPoint(here.lat + 0.016, here.lng)), listOf(area), 1))
        assertNotNull(SavedStreets.needed(listOf(here), listOf(area), SavedStreets.FRESH_FOR + 1))
        assertNotNull("old streets still work", SavedStreets.areas(here, at(1, 1), listOf(area)))
    }

    @Test fun keepsSixAreasNeverDroppingWhereSheStays() = runBlocking {
        val streets = StreetStore(folder())
        val home = GeoPoint(40.0, -72.0)
        for (i in 0 until 9) GeoPoint(40.0 + i, -72.0).let { streets.put(grid(0, 2), it, 1000.0, i.toLong(), listOf(home, it)) }
        assertEquals(SavedStreets.KEEP_AREAS, streets.areas().size)
        assertTrue(streets.areas().any { SavedStreets.covers(it.box, home) })
        streets.put(grid(0, 2), home, 1000.0, 99, listOf(home))
        assertEquals("the same place again replaces the old one", SavedStreets.KEEP_AREAS, streets.areas().size)
    }

    @Test fun wordsAndNamesWithNoConnection() {
        assertEquals(WalkTo.SERVERS_BUSY, WalkTo.noStreets(online = true)); assertEquals(WalkTo.NOT_SAVED, WalkTo.noStreets(online = false))
        val places = listOf("Yale Police Department", "Hospital São João", "NHPD").map { FoundPlace(it, at(0, 0)) }
        assertEquals("NHPD", WalkTo.savedMatch("nhpd", places)?.name); assertEquals("Hospital São João", WalkTo.savedMatch("sao joao", places)?.name)
        assertNull(WalkTo.savedMatch("pd", places)); assertNull(WalkTo.savedMatch("", places)); assertNull(WalkTo.savedMatch("Navy Pier", places))
    }

    @Test fun onlyTheTagsTheRouterReadsAreKept() {
        assertEquals(mapOf("highway" to "residential"), SavedStreets.slim(grid(0, 2)).first().tags)
    }
}
