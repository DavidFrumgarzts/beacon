package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.ask.AskBeaconRules
import app.homeward.features.nearhelp.EmergencyNumbers
import app.homeward.features.nearhelp.NearHelp
import app.homeward.features.safeplace.SafePlacePicker
import app.homeward.features.safetypack.DemoRioPack
import app.homeward.features.safetypack.SafePlace
import org.junit.Assert.*
import org.junit.Test

// Checks that far from the saved pack's city nothing from that pack is shown as "near her".
class NearHelpTest {
    private val pack = DemoRioPack.pack
    private val lapa = GeoPoint(-22.9095, -43.18421)
    private val chicago = GeoPoint(41.8960, -87.6350)
    private val station = SafePlace("18th District Police", "police", 41.9032, -87.6434, open24h = true)

    @Test fun farOnlyWhenEverythingInThePackIsOver100Km() {
        assertFalse(NearHelp.farFromPack(lapa, pack))
        assertFalse(NearHelp.farFromPack(GeoPoint(-22.5, -43.18), pack)) // about 45 km north of Lapa
        assertTrue(NearHelp.farFromPack(chicago, pack))
        assertTrue(NearHelp.farFromPack(chicago, pack.copy(safePlaces = emptyList(), zones = emptyList()))) // a pack with nothing in it
    }

    @Test fun nearThePackThePoliceButtonIsThePacks() {
        assertEquals(NearHelp.Call("190", "Police 190"), NearHelp.police(far = false, pack, "us"))
        assertEquals(NearHelp.Call("192", "Ambulance 192"), NearHelp.ambulance(far = false, pack, ""))
    }

    @Test fun farAwayItIsTheNumberOfTheCountrySheIsIn() {
        assertEquals(NearHelp.Call("911", "Police 911"), NearHelp.police(far = true, pack, "us"))
        assertEquals(NearHelp.Call("112", "Police 112"), NearHelp.police(far = true, pack, "PT"))
        assertEquals(NearHelp.Call("101", "Ambulance 101"), NearHelp.ambulance(far = true, pack, "il"))
    }

    @Test fun farAwayWithNoCountryThePacksNumberNamesItsCountry() {
        assertEquals(NearHelp.Call("190", "Police 190 (Brazil)"), NearHelp.police(far = true, pack, ""))
        assertEquals(NearHelp.Call("190", "Police 190 (Brazil)"), NearHelp.police(far = true, pack, "zz"))
    }

    @Test fun numbersAreTheWebsitesTable() {
        assertEquals(EmergencyNumbers.Numbers("190", "192"), EmergencyNumbers.forCountry("br"))
        assertEquals(EmergencyNumbers.Numbers("999", "999"), EmergencyNumbers.forCountry("GB"))
        assertEquals(EmergencyNumbers.Numbers("112", "112"), EmergencyNumbers.forCountry("de"))
        assertNull(EmergencyNumbers.forCountry("zz"))
        assertNull(EmergencyNumbers.forCountry(null))
    }

    @Test fun theBoxSearchedIsAroundHer() {
        val box = NearHelp.box(chicago)
        assertTrue(box.south < chicago.lat && chicago.lat < box.north && box.west < chicago.lng && chicago.lng < box.east)
        assertEquals(0.04, box.north - box.south, 1e-9)
    }

    @Test fun nearItsCityThePackIsUnchanged() {
        assertSame(pack, NearHelp.packFor(lapa, pack, listOf(station), "us"))
        assertSame(pack, NearHelp.packFor(null, pack, listOf(station), "us"))
    }

    @Test fun farAwayNoPlaceFromThePackIsOffered() {
        val none = NearHelp.packFor(chicago, pack, emptyList(), "us")
        assertTrue(none.safePlaces.isEmpty()); assertTrue(none.zones.isEmpty())
        assertNull(SafePlacePicker.pick(chicago, none.safePlaces, 1))
        assertEquals("911", none.police); assertEquals("911", none.ambulance)
        assertEquals("No open place to get help is saved nearby. Police: 911.", AskBeaconRules.answer("Where can I get help?", none, chicago, 1))

        val some = NearHelp.packFor(chicago, pack, listOf(station), "")
        assertEquals(listOf(station), some.safePlaces)
        assertEquals("190", some.police) // the country isn't known: the saved number stays
        assertEquals("18th District Police", SafePlacePicker.pick(chicago, some.safePlaces, 1)?.place?.name)
    }

    @Test fun thePlainLine() = assertEquals("No saved places near you yet.", NearHelp.NONE)
}
