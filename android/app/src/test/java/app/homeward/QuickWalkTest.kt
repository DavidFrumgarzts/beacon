package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.walkroute.FoundPlace
import app.homeward.features.walkroute.QuickWalk
import app.homeward.features.walkroute.WalkTo
import app.homeward.features.walkroute.WalkWay
import org.junit.Assert.*
import org.junit.Test

// Checks the quick walk: reading the routing server's answer, whether its line touches an area to avoid (then
// Beacon's own router takes over), and the words shown for it (same sentence as the website).
class QuickWalkTest {
    // A red square about 44 m wide around (0, 0.001). Shapes are [[lat, lng], ...].
    private val red = listOf(listOf(listOf(-0.0002, 0.0008), listOf(-0.0002, 0.0012), listOf(0.0002, 0.0012), listOf(0.0002, 0.0008)))

    @Test fun aLineThatMissesEveryRedAreaTouchesNone() {
        assertFalse(QuickWalk.touches(listOf(GeoPoint(0.001, 0.0), GeoPoint(0.001, 0.002)), red))
        assertFalse(QuickWalk.touches(listOf(GeoPoint(0.0, 0.0), GeoPoint(0.0, 0.002)), emptyList()))
        assertFalse(QuickWalk.touches(emptyList(), red))
    }

    @Test fun aLineThatCutsARedAreaBetweenTwoOfItsPointsTouchesIt() {
        // Straight through, both ends far outside (about 222 m apart).
        assertTrue(QuickWalk.touches(listOf(GeoPoint(0.0, 0.0), GeoPoint(0.0, 0.002)), red))
        // Across one corner only: about 24 m of the line is inside, and no point of the line is.
        assertTrue(QuickWalk.touches(listOf(GeoPoint(0.00125, 0.0025), GeoPoint(-0.00155, -0.0003)), red))
        // The same slope moved away from the corner: misses.
        assertFalse(QuickWalk.touches(listOf(GeoPoint(0.001, 0.0025), GeoPoint(-0.0018, -0.0003)), red))
    }

    @Test fun aLineThatEndsOrStartsInsideARedAreaTouchesIt() {
        assertTrue(QuickWalk.touches(listOf(GeoPoint(0.001, 0.0), GeoPoint(0.001, 0.001), GeoPoint(0.0001, 0.001)), red))
        assertTrue(QuickWalk.touches(listOf(GeoPoint(0.0001, 0.001), GeoPoint(0.001, 0.001)), red))
    }

    @Test fun readsTheRoutingServersAnswerAtBeaconsWalkingPace() {
        val walk = QuickWalk.read("""{"code":"Ok","routes":[{"geometry":{"coordinates":[[-87.635,41.896],[-87.63,41.896],[-87.63,41.892]],"type":"LineString"},"legs":[{"steps":[],"distance":2912.4,"duration":2100}],"distance":2912.4,"duration":2100}],"waypoints":[]}""".byteInputStream())!!
        assertEquals(listOf(GeoPoint(41.896, -87.635), GeoPoint(41.896, -87.63), GeoPoint(41.892, -87.63)), walk.path)
        assertEquals(2912, walk.metres)
        assertEquals(36, walk.minutes) // 2912 m at 80 m a minute, not the server's 35
        assertEquals(0, walk.dangerMetres)
        assertNull(QuickWalk.read("""{"code":"NoRoute","message":"Impossible route between points"}""".byteInputStream()))
        assertNull(QuickWalk.read("""{"code":"Ok","routes":[{"geometry":{"coordinates":[[-87.635,41.896]]},"distance":0}]}""".byteInputStream()))
        assertNull(QuickWalk.read("<html>busy</html>".byteInputStream()))
    }

    @Test fun asksForTheWalkBetweenTheTwoPoints() {
        assertEquals("https://routing.openstreetmap.de/routed-foot/route/v1/foot/-87.635000,41.896000;-87.604300,41.891700?overview=full&geometries=geojson&steps=false",
            QuickWalk.url(GeoPoint(41.896, -87.635), GeoPoint(41.8917, -87.6043)))
    }

    @Test fun theQuickWalkSaysOnlyWhatWasChecked() {
        val route = QuickWalk.read("""{"code":"Ok","routes":[{"geometry":{"coordinates":[[-87.635,41.896],[-87.63,41.892]]},"distance":2912.4}]}""".byteInputStream())!!
        val walk = WalkWay(FoundPlace("Navy Pier", GeoPoint(41.892, -87.63)), route, null, quick = true)
        assertEquals("2.9 km · 36 min. No areas to avoid on the way.", WalkTo.text(walk))
        assertFalse(walk.showShortest) // one line, so no "Blue: … Grey dashes: …"
        assertEquals("Walk to Navy Pier", WalkTo.cardTitle(walk))
    }
}
