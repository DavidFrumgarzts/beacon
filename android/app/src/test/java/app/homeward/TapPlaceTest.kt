package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.walkroute.FoundPlace
import app.homeward.features.walkroute.TapElement
import app.homeward.features.walkroute.TapPlace
import app.homeward.features.walkroute.TapPoint
import org.junit.Assert.*
import org.junit.Test

// Checks the place under a tap on Home's map: the question asked to OpenStreetMap, reading its answer, and
// picking the nearest named place.
class TapPlaceTest {
    private val tap = GeoPoint(41.896, -87.635)

    // Shaped like a real answer from the map servers: a gallery (a building, with a center), a cafe (a point),
    // a bench with no name, and a named street (not a place).
    private val sample = """
    {"version":0.6,"elements":[
     {"type":"way","id":1,"center":{"lat":41.8958631,"lon":-87.6351366},"tags":{"name":"Gruen Gallery","tourism":"gallery","building":"yes"}},
     {"type":"node","id":2,"lat":41.89601,"lon":-87.63502,"tags":{"amenity":"cafe","name":"Corner Cafe"}},
     {"type":"node","id":3,"lat":41.896,"lon":-87.635,"tags":{"amenity":"bench"}},
     {"type":"way","id":4,"center":{"lat":41.896,"lon":-87.635},"tags":{"highway":"residential","name":"West Superior Street"}}
    ]}""".trimIndent()

    @Test fun asksForNamedBusinessesAndSightsWithin25MetresOfTheTap() {
        val q = TapPlace.query(tap)
        assertTrue(q.startsWith("[out:json]"))
        assertEquals(2, Regex(Regex.escape("nwr(around:25,41.896000,-87.635000)[\"name\"]")).findAll(q).count())
        assertTrue(q.contains("amenity|shop|tourism|leisure|office|public_transport"))
        assertTrue(q.contains("[\"railway\"=\"station\"]"))
        assertTrue(q.endsWith("out center tags 40;"))
    }

    @Test fun theQueryUsesDotsForDecimalsInEveryLanguage() {
        val before = java.util.Locale.getDefault()
        java.util.Locale.setDefault(java.util.Locale.GERMANY)
        try { assertTrue(TapPlace.query(tap).contains("41.896000,-87.635000")) } finally { java.util.Locale.setDefault(before) }
    }

    @Test fun onlyWhenThePlacesAreReadable() {
        assertTrue(TapPlace.readable(16.0))
        assertTrue(TapPlace.readable(18.5))
        assertFalse(TapPlace.readable(15.9))
    }

    @Test fun picksTheNearestNamedPlaceAtItsOwnSpot() {
        val elements = TapPlace.read(sample.byteInputStream())!!
        assertEquals(4, elements.size)
        assertEquals(FoundPlace("Corner Cafe", GeoPoint(41.89601, -87.63502)), TapPlace.nearest(elements, tap))
    }

    @Test fun aBuildingIsReachedAtItsCenter() {
        val elements = TapPlace.read(sample.byteInputStream())!!
        assertEquals(FoundPlace("Gruen Gallery", GeoPoint(41.8958631, -87.6351366)), TapPlace.nearest(elements, GeoPoint(41.89586, -87.63514)))
    }

    @Test fun aStationCounts() {
        val station = TapElement(center = TapPoint(41.8962, -87.6351), tags = mapOf("railway" to "station", "name" to "Chicago"))
        assertEquals("Chicago", TapPlace.nearest(listOf(station), tap)?.name)
    }

    @Test fun nothingNamedMeansNoPlace() {
        val unnamed = TapElement(lat = 41.896, lon = -87.635, tags = mapOf("shop" to "bakery"))
        val blank = TapElement(lat = 41.896, lon = -87.635, tags = mapOf("shop" to "bakery", "name" to "  "))
        val street = TapElement(center = TapPoint(41.896, -87.635), tags = mapOf("highway" to "residential", "name" to "Main Street"))
        val nowhere = TapElement(tags = mapOf("shop" to "bakery", "name" to "Lost Bakery"))
        assertNull(TapPlace.nearest(listOf(unnamed, blank, street, nowhere), tap))
        assertNull(TapPlace.nearest(emptyList(), tap))
    }

    @Test fun anEmptyStreetIsAnAnswerButABusyServerIsNot() {
        assertEquals(emptyList<TapElement>(), TapPlace.read("""{"elements":[]}""".byteInputStream()))
        assertNull(TapPlace.read("""{"elements":[],"remark":"runtime error: Query timed out"}""".byteInputStream()))
        assertNull(TapPlace.read("<html>busy</html>".byteInputStream()))
    }
}
