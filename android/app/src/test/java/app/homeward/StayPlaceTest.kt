package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.stay.StayPlace
import app.homeward.features.stay.StayPlaces
import app.homeward.features.stay.StayResult
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.junit.Assert.*
import org.junit.Test

// Checks the place she is staying: reading the map search's answer, what is kept, and the line for each result.
class StayPlaceTest {
    private val hit = """[{"place_id":1,"lat":"38.7139","lon":"-9.1394","name":"","type":"house","addresstype":"building",
        "display_name":"10, Rua Garrett, Lisbon, Portugal","address":{"road":"Rua Garrett","city":"Lisbon","country":"Portugal","country_code":"PT"}}]"""

    @Test fun readsTheFirstHit() {
        val place = StayPlaces.parse(hit, "  Rua Garrett 10, Lisbon, Portugal ", now = 1234L)
        assertEquals(StayPlace("Rua Garrett 10, Lisbon, Portugal", 38.7139, -9.1394, "pt", 1234L), place)
        assertEquals(GeoPoint(38.7139, -9.1394), place!!.at)
    }

    @Test fun keepsTheNameAsTypedAndAtMost200Characters() {
        assertEquals("my flat", StayPlaces.parse(hit, "my flat", 0)!!.name)
        assertEquals(200, StayPlaces.parse(hit, "a".repeat(300), 0)!!.name.length)
    }

    @Test fun aHitWithoutACountryIsStillSaved() =
        assertEquals("", StayPlaces.parse("""[{"lat":"1.5","lon":"2.5"}]""", "Somewhere 1", 0)!!.countryCode)

    @Test fun isNullWhenNothingUsableWasFound() {
        assertNull(StayPlaces.parse("[]", "Nowhere street 1", 0))
        assertNull(StayPlaces.parse("not json", "Rua Garrett 10", 0))
        assertNull(StayPlaces.parse("""[{"lat":"abc","lon":"2"}]""", "Rua Garrett 10", 0))
        assertNull(StayPlaces.parse("""[{"lat":"95","lon":"2"}]""", "Rua Garrett 10", 0))
        assertNull(StayPlaces.parse("""[{"lon":"2"}]""", "Rua Garrett 10", 0))
        assertNull(StayPlaces.parse(hit, "   ", 0))
    }

    @Test fun savedFileRoundTrips() {
        val place = StayPlace("Rua Garrett 10, Lisbon", 38.7139, -9.1394, "pt", 99L)
        assertEquals(place, Json.decodeFromString<StayPlace>(Json.encodeToString(place)))
    }

    @Test fun theLineForEachResult() {
        assertEquals("Saved.", StayResult.Saved.message)
        assertEquals("Beacon will use it as the place you are staying.", StayResult.Saved.about)
        StayResult.entries.filter { it != StayResult.Saved }.forEach { assertEquals(null, it.about) } // errors are always in view
        assertEquals("Beacon couldn't find that address on the map. Try adding the city and country.", StayResult.NotFound.message)
        assertEquals("Beacon needs a connection once to find the address.", StayResult.NoConnection.message)
        assertTrue(StayResult.NotSaved.message.isNotBlank())
        assertEquals("Finding your address on the map…", StayPlaces.FINDING)
    }

    @Test fun thePinSaysWhatItIs() =
        assertEquals("Where you are staying: Rua Garrett 10, Lisbon", StayPlaces.pinLabel(StayPlace("Rua Garrett 10, Lisbon", 0.0, 0.0, "pt", 0)))
}
