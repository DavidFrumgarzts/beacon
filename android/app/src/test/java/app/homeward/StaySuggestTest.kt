package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.stay.StaySuggest
import org.junit.Assert.*
import org.junit.Test

// The addresses suggested while she types (Photon's answers).
class StaySuggestTest {
    private fun place(properties: String, lng: String = "-9.14", lat: String = "38.71") = """{"geometry":{"coordinates":[$lng,$lat],"type":"Point"},"properties":{$properties}}"""
    private fun answer(vararg places: String) = """{"features":[${places.joinToString(",")}],"type":"FeatureCollection"}"""

    @Test fun readsTheAddressItsPointAndItsCountry() {
        val hotel = StaySuggest.parse(answer(place(""""name":"Hotel Lisboa","street":"Rua Barata Salgueiro","housenumber":"5","city":"Lisbon","country":"Portugal","countrycode":"PT"""")), 7).single()
        assertEquals("Hotel Lisboa, Rua Barata Salgueiro 5, Lisbon, Portugal", hotel.name)
        assertEquals(GeoPoint(38.71, -9.14), hotel.at)
        assertEquals("pt" to 7L, hotel.countryCode to hotel.savedAt)
    }

    @Test fun aHouseHasNoNameAndACityIsNamedOnce() {
        assertEquals(listOf("Rua Augusta 10, Lisbon", "Lisbon, Portugal"),
            StaySuggest.parse(answer(place(""""street":"Rua Augusta","housenumber":"10","city":"Lisbon""""), place(""""name":"Lisbon","city":"Lisbon","country":"Portugal"""")), 0).map { it.name })
    }

    @Test fun nothingIsMadeUp() {
        assertTrue(StaySuggest.parse(answer(place(""""country":"Portugal""""), place(""""name":"A"""", lat = "138"), place(""""name":"Lisbon","type":"city""""), """{"properties":{"name":"B"}}"""), 0).isEmpty())
        assertTrue(StaySuggest.parse("<html>busy</html>", 0).isEmpty())
    }

    @Test fun atMostFourAndNoneTwice() {
        val many = (1..6).map { place(""""name":"Hotel $it"""") }
        assertEquals(listOf("Hotel 1", "Hotel 2", "Hotel 3", "Hotel 4"), StaySuggest.parse(answer(many[0], *many.toTypedArray()), 0).map { it.name })
    }

    @Test fun herPlaceIsRoundedInTheQuestion() {
        assertEquals("https://photon.komoot.io/api/?q=Rua+Augusta+10&lat=38.71&lon=-9.14&limit=8&lang=en", StaySuggest.url("Rua Augusta 10", GeoPoint(38.71234, -9.13987)))
        assertEquals("https://photon.komoot.io/api/?q=Hotel&limit=8&lang=en", StaySuggest.url("Hotel", null))
    }
}
