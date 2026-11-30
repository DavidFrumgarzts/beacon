package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.walkroute.FoundPlace
import app.homeward.features.walkroute.StreetPoint
import app.homeward.features.walkroute.StreetWay
import app.homeward.features.walkroute.WalkRouter
import app.homeward.features.walkroute.WalkTo
import app.homeward.features.walkroute.WalkWay
import org.junit.Assert.*
import org.junit.Test

// Checks the walk to a place typed into Ask Beacon: the route goes around a red area, both ends land on the main
// street network, reading the map servers' answers, and the words shown (same wording as the website).
class WalkRouterTest {
    // A straight street A-B-C (about 222 m) and a detour A-D-E-C (about 445 m). The red area covers the straight street.
    private val a = GeoPoint(0.0, 0.0)
    private val c = GeoPoint(0.0, 0.002)
    private fun way(vararg points: Pair<Double, Double>, kind: String = "residential") = StreetWay(mapOf("highway" to kind), points.map { StreetPoint(it.first, it.second) })
    private val straight = way(0.0 to 0.0, 0.0 to 0.001, 0.0 to 0.002)
    private val detour = listOf(way(0.0 to 0.0, 0.001 to 0.0), way(0.001 to 0.0, 0.001 to 0.002), way(0.001 to 0.002, 0.0 to 0.002))
    private val red = listOf(listOf(listOf(-0.0002, 0.0003), listOf(-0.0002, 0.0017), listOf(0.0002, 0.0017), listOf(0.0002, 0.0003)))
    private val place = FoundPlace("Navy Pier", c)

    @Test fun goesAroundTheRedAreaAndKeepsTheShortestWayToCompare() {
        val (safe, fastest) = WalkRouter.between(WalkRouter.graph(detour + straight, red), a, c)!!
        assertEquals(0, safe.dangerMetres)
        assertTrue(safe.metres in 444..446)
        assertEquals(6, safe.minutes)
        assertEquals(listOf(a, c), listOf(safe.path.first(), safe.path.last()))
        assertTrue(fastest!!.metres in 221..223)
        assertEquals(fastest.metres, fastest.dangerMetres)
        val walk = WalkWay(place, safe, fastest)
        assertTrue(walk.showShortest)
        assertEquals("Walk to Navy Pier", WalkTo.cardTitle(walk))
        assertEquals("${safe.metres} m · 6 min on busy, lit streets. 3 min longer than the fastest way, and it stays on busier streets. It goes around the areas to avoid.", WalkTo.text(walk))
    }

    @Test fun withNoRedAreaTheTwoWaysAreTheSameAndOnlyOneIsShown() {
        val (safe, fastest) = WalkRouter.between(WalkRouter.graph(detour + straight), a, c)!!
        assertEquals(fastest!!.metres, safe.metres)
        val walk = WalkWay(place, safe, fastest)
        assertFalse(walk.showShortest)
        assertEquals("${safe.metres} m · 3 min on busy, lit streets.", WalkTo.text(walk))
    }

    @Test fun saysSoWhenThereIsNoWayAroundARedArea() {
        val (safe, fastest) = WalkRouter.between(WalkRouter.graph(listOf(straight), red), a, c)!!
        assertTrue(safe.dangerMetres > 200)
        assertEquals("${safe.metres} m · 3 min. There's no way around it: this route goes through an area to avoid for ${safe.dangerMetres} m. Stay on the main road and keep your phone ready.",
            WalkTo.text(WalkWay(place, safe, fastest)))
    }

    @Test fun anAddressOnABitOfPathJoinedToNothingStillGetsARoute() {
        val courtyard = way(0.00001 to 0.00201, 0.00002 to 0.00202, kind = "footway") // nearest to the address, joined to nothing
        val g = WalkRouter.graph(detour + straight + courtyard)
        val (safe, _) = WalkRouter.between(g, a, GeoPoint(0.00001, 0.00201))!!
        assertEquals(c, safe.path.last())
        assertNull(WalkRouter.between(WalkRouter.graph(emptyList()), a, c)) // no streets: no route
        assertNull(WalkRouter.between(g, a, GeoPoint(0.00001, 0.00001)))     // both ends on the same corner
    }

    @Test fun leavesOutStreetsYouCannotWalkOnAndPrefersBusyLitOnes() {
        assertFalse(WalkRouter.walkable(mapOf("highway" to "motorway")))
        assertFalse(WalkRouter.walkable(mapOf("highway" to "service", "access" to "private")))
        assertTrue(WalkRouter.walkable(mapOf("highway" to "service", "access" to "private", "foot" to "yes")))
        assertFalse(WalkRouter.walkable(mapOf("leisure" to "park")))
        assertTrue(WalkRouter.safetyFactor(mapOf("highway" to "primary", "lit" to "yes")) < WalkRouter.safetyFactor(mapOf("highway" to "residential")))
        assertTrue(WalkRouter.safetyFactor(mapOf("highway" to "service", "service" to "alley")) > WalkRouter.safetyFactor(mapOf("highway" to "service")))
    }

    @Test fun asksForTheStreetsInTheBoxAroundBothEnds() {
        val box = WalkRouter.box(GeoPoint(41.88, -87.63), GeoPoint(41.89, -87.61))
        assertTrue(box[0] < 41.88 - 0.006 && box[2] > 41.89 + 0.006 && box[1] < -87.63 - 0.008 && box[3] > -87.61 + 0.008)
        assertEquals("[out:json][timeout:60];way[\"highway\"](1.000000,2.000000,3.000000,4.500000);out geom tags;", WalkRouter.query(listOf(1.0, 2.0, 3.0, 4.5)))
    }

    @Test fun readsTheStreetsAndKnowsATimedOutAnswerIsNotOne() {
        val ways = WalkRouter.read("""{"version":0.6,"elements":[{"type":"way","id":1,"bounds":{"minlat":0},"nodes":[1,2],"geometry":[{"lat":0,"lon":0},{"lat":0,"lon":0.001}],"tags":{"highway":"residential","name":"Rua A"}}]}""".byteInputStream())!!
        assertEquals(1, ways.size)
        assertEquals(2, WalkRouter.graph(ways).nodes.size)
        assertEquals(0, WalkRouter.read("""{"elements":[]}""".byteInputStream())!!.size)
        assertNull(WalkRouter.read("""{"elements":[],"remark":"runtime error: Query timed out"}""".byteInputStream()))
        assertNull(WalkRouter.read("<html>busy</html>".byteInputStream()))
    }

    @Test fun readsThePlaceFromTheMapSearch() {
        val found = WalkTo.parsePlace("""[{"name":"Navy Pier","lat":"41.8917","lon":"-87.6043","display_name":"Navy Pier, Chicago"}]""", "navy pier")!!
        assertEquals(FoundPlace("Navy Pier", GeoPoint(41.8917, -87.6043)), found)
        assertEquals("233 S Wacker Dr", WalkTo.parsePlace("""[{"name":"","lat":"41.8789","lon":"-87.6359"}]""", "233 S Wacker Dr")!!.name)
        assertNull(WalkTo.parsePlace("[]", "nowhere"))
        assertNull(WalkTo.parsePlace("busy", "nowhere"))
    }

    @Test fun saysPlainlyWhenItCannotShowAWalk() {
        assertEquals("I couldn't find \"Navy Peer\" on the map. Try the full address with the city.", WalkTo.notFound("Navy Peer"))
        assertEquals("Navy Pier is 12.4 km away, too far for a walking route. Beacon's routes are for walking.", WalkTo.tooFar(place, 12400))
        assertEquals("I couldn't find a walking route to Navy Pier.", WalkTo.noRoute(place))
    }
}
