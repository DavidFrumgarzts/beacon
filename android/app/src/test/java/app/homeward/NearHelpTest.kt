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

    private fun sos(here: GeoPoint?, code: String, fresh: Boolean = true, saved: Boolean = true, nearby: List<SafePlace> = emptyList(), from: app.homeward.features.safetypack.SafetyPack = pack) =
        NearHelp.packForSos(here, fresh, from, saved, nearby, code)

    @Test fun sosInThePacksCityUsesThePack() {
        assertSame(pack, sos(lapa, "br"))
        assertSame(pack, sos(lapa, "us")) // a fresh fix in Rio beats the network (the emulator always says "us")
        assertSame(pack, sos(lapa, "", saved = false))
        assertSame(pack, sos(null, "br"))
        assertSame(pack, sos(null, "")) // nothing known: the pack she saved is the best there is
    }

    @Test fun sosInANewCountryHasThatCountrysHelp() {
        val there = sos(chicago, "us", nearby = listOf(station))
        assertEquals("911", there.police); assertEquals("911", there.ambulance)
        assertEquals(listOf(station), there.safePlaces); assertTrue(there.zones.isEmpty())
        assertEquals("United States", there.country); assertEquals("United States", there.city)
        assertEquals("", there.embassyName); assertEquals("", there.embassyPhone)
        assertEquals(pack.localPhrases.map { it.english }, there.localPhrases.map { it.local }) // never Portuguese here
    }

    @Test fun sosJustLandedFollowsTheNetworkNotAnOldFix() {
        val landed = sos(lapa, "fr", fresh = false, nearby = listOf(station))
        assertEquals("112", landed.police); assertEquals("France", landed.country)
        assertTrue(landed.safePlaces.isEmpty()) // what was found around the old fix isn't near her
        assertEquals("999", sos(null, "gb").police)
        assertSame(pack, sos(lapa, "", fresh = false)) // no network to say she left
    }

    @Test fun sosWithNoKnownCountryCalls112() {
        for (code in listOf("", "zz")) {
            val unknown = sos(chicago, code)
            assertEquals("112", unknown.police); assertEquals("112", unknown.ambulance); assertEquals("an unknown country", unknown.city)
            assertTrue(unknown.localPhrases.all { it.local == it.english })
        }
        assertEquals("112", sos(null, "", saved = false).police) // the built-in Rio pack says nothing about where she is
    }

    @Test fun sosInAnotherCityOfThePacksCountryKeepsItsPhrases() {
        val saoPaulo = sos(GeoPoint(-23.5505, -46.6333), "br")
        assertEquals("190", saoPaulo.police); assertEquals("192", saoPaulo.ambulance)
        assertEquals(pack.localPhrases, saoPaulo.localPhrases); assertEquals("Brazil", saoPaulo.country)
        assertTrue(saoPaulo.safePlaces.isEmpty())
        // Kenya isn't in the table, but the pack is for Kenya: its own number, not 112.
        assertEquals("999", sos(GeoPoint(-1.29, 36.82), "ke", from = pack.copy(country = "Kenya", police = "999")).police)
    }

    @Test fun thePlainLine() = assertEquals("No saved places near you yet.", NearHelp.NONE)
}
