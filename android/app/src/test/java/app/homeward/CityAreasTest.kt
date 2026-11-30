package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.cityareas.CityArea
import app.homeward.features.cityareas.CityAreas
import app.homeward.features.cityareas.CityLook
import app.homeward.features.cityareas.FoundCity
import app.homeward.features.safetypack.ZoneLevel
import org.junit.Assert.*
import org.junit.Test

// Checks another city's areas to avoid: which city a question names (same cases as web/tests/arearesearch.test.js),
// reading the map search and the server's answer, the 20 km filter, and the words shown.
class CityAreasTest {
    private val lisbon = FoundCity("Lisbon", "Portugal", GeoPoint(38.7078, -9.1366))
    private fun square(lat: Double, lng: Double, d: Double = 0.002) = listOf(listOf(lat, lng), listOf(lat, lng + d), listOf(lat + d, lng + d), listOf(lat + d, lng))
    private fun area(name: String, lat: Double = 38.71, lng: Double = -9.14) = CityArea(name, "Pickpockets reported.", 22, 5, square(lat, lng), listOf("wikivoyage.org"))

    @Test fun findsTheCityInQuestionsAboutItsAreas() {
        assertEquals("Lisbon", CityAreas.cityAsked("Show me the dangerous areas in Lisbon"))
        assertEquals("new haven", CityAreas.cityAsked("show dangerous areas in new haven on the map"))
        assertEquals("Naples", CityAreas.cityAsked("Is Naples safe?"))
        assertEquals("Rio de Janeiro", CityAreas.cityAsked("where not to stay in Rio de Janeiro"))
        assertEquals("São Paulo", CityAreas.cityAsked("Which neighbourhoods should I avoid in São Paulo at night?"))
        assertEquals("Tel Aviv", CityAreas.cityAsked("looking for a safe hotel in Tel Aviv"))
    }

    @Test fun isNullWhenNoOtherPlaceIsNamed() {
        for (q in listOf("Which areas should I avoid?", "I'm in a dangerous area", "Is it safe to walk here at night?", "I think I'm being followed", "Where can I get help?",
            "Is a ticket seller in Battery Park legit?", "Way back to my hotel", "What's the emergency number?", "is this area safe", "I feel unsafe in the park")) assertNull(q, CityAreas.cityAsked(q))
    }

    @Test fun readsACityFromTheMapSearch() {
        val hit = """[{"lat":"38.7077507","lon":"-9.1365919","name":"Lisboa","type":"administrative","addresstype":"city","address":{"city":"Lisbon","country":"Portugal"}}]"""
        assertEquals(FoundCity("Lisbon", "Portugal", GeoPoint(38.7077507, -9.1365919)), CityAreas.parseCity(hit))
        // No address type: the plain type decides. No city in the address: the result's own name.
        assertEquals("Positano", CityAreas.parseCity("""[{"lat":"40.6","lon":"14.5","name":"Positano","type":"village","address":{"country":"Italy"}}]""")?.name)
    }

    @Test fun aCityNeedsACountryAndTheRightKind() {
        assertNull(CityAreas.parseCity("[]"))
        assertNull(CityAreas.parseCity("not json"))
        assertNull(CityAreas.parseCity("""[{"lat":"1","lon":"2","name":"Tower Bridge","addresstype":"tourism","address":{"city":"London","country":"United Kingdom"}}]"""))
        assertNull(CityAreas.parseCity("""[{"lat":"1","lon":"2","name":"Atlantis","addresstype":"city","address":{"city":"Atlantis"}}]"""))
    }

    @Test fun readsTheServersAnswer() {
        val data = mapOf("cached" to true, "partial" to false, "areas" to listOf(
            mapOf("id" to "a1", "name" to "Intendente", "why" to "Robberies reported at night.", "fromHour" to 22, "toHour" to 5L,
                "ring" to listOf(listOf(38.72, -9.135), listOf(38.72, -9.13), listOf(38.725, -9.13)),
                "sources" to listOf(mapOf("url" to "https://en.wikivoyage.org/wiki/Lisbon", "site" to "wikivoyage.org"), mapOf("url" to "https://www.gov.uk/x", "site" to "gov.uk"))),
            mapOf("name" to "No shape", "ring" to listOf(listOf(38.72, -9.135))),
            mapOf("why" to "No name", "ring" to listOf(listOf(1.0, 2.0), listOf(1.0, 3.0), listOf(2.0, 3.0))),
        ))
        val areas = CityAreas.parseAreas(data)!!
        assertEquals(1, areas.size)
        assertEquals(CityArea("Intendente", "Robberies reported at night.", 22, 5, listOf(listOf(38.72, -9.135), listOf(38.72, -9.13), listOf(38.725, -9.13)), listOf("wikivoyage.org", "gov.uk")), areas[0])
        // Hours left out mean all day.
        val allDay = CityAreas.parseAreas(mapOf("areas" to listOf(mapOf("name" to "X", "ring" to square(1.0, 2.0)))))!![0]
        assertEquals(0 to 24, allDay.fromHour to allDay.toHour)
    }

    @Test fun anAnswerThatIsNotOneIsNull() {
        assertNull(CityAreas.parseAreas(null))
        assertNull(CityAreas.parseAreas("areas"))
        assertNull(CityAreas.parseAreas(mapOf("error" to "nope")))
        // The research didn't run (partial, nothing found): not the same as "no areas".
        assertNull(CityAreas.parseAreas(mapOf("areas" to emptyList<Any>(), "partial" to true)))
        assertEquals(emptyList<CityArea>(), CityAreas.parseAreas(mapOf("areas" to emptyList<Any>(), "partial" to false)))
    }

    @Test fun aTinyShapeBecomesAnEightSidedAreaAroundItsMiddle() {
        val corner = listOf(listOf(38.71, -9.14), listOf(38.71, -9.1399), listOf(38.7101, -9.1399), listOf(38.7101, -9.14)) // about 10 m across
        val big = CityAreas.seen(corner)
        assertEquals(8, big.size)
        val middle = GeoPoint(38.71005, -9.13995)
        big.forEach { assertEquals(120.0, middle.metersTo(GeoPoint(it[0], it[1])), 2.0) }
        assertEquals(listOf(38.711136, -9.13995), big[0]) // straight north, to 6 decimals
    }

    @Test fun aShapeBigEnoughToSeeIsKept() {
        val block = square(38.71, -9.14) // about 220 m across
        assertSame(block, CityAreas.seen(block))
    }

    @Test fun keepsOnlyAreasWithin20KmOfTheCity() {
        val near = CityAreas.near(lisbon, listOf(area("Intendente"), area("Same name, another town", lat = 39.2), area("Corner").copy(ring = square(38.71, -9.14, 0.0001))))
        assertEquals(listOf("Intendente", "Corner"), near.map { it.name })
        assertEquals(8, near[1].ring.size) // and the tiny one is big enough to see
    }

    @Test fun theAnswerNamesUpToSixAreas() {
        assertEquals("1 area to avoid at night in Lisbon, Portugal: Intendente. From travel advice and local reports; open the map to see where they are.",
            CityAreas.answer(CityLook(lisbon, listOf(area("Intendente")))))
        val seven = CityAreas.answer(CityLook(lisbon, (1..7).map { area("Area $it") }))
        assertTrue(seven.startsWith("7 areas to avoid at night in Lisbon, Portugal: Area 1; Area 2; Area 3; Area 4; Area 5; Area 6; and more. "))
        assertFalse(seven.contains("Area 7"))
    }

    @Test fun noAreasIsSaidPlainly() {
        val none = CityLook(lisbon, emptyList())
        assertEquals("I found no areas to avoid named for Lisbon, Portugal in travel advice or reports. That doesn't mean everywhere there is safe: ask your hotel which streets to skip at night.", CityAreas.answer(none))
        assertEquals("Lisbon: no areas to avoid at night", CityAreas.cardTitle(none))
        assertEquals("None named in travel advice or reports. That doesn't mean everywhere is safe.", CityAreas.cardNote(none))
    }

    @Test fun theCardTheWaitingLineAndTheTap() {
        val look = CityLook(lisbon, listOf(area("Intendente"), area("Martim Moniz")))
        assertEquals("Lisbon: 2 areas to avoid at night", CityAreas.cardTitle(look))
        assertEquals("Lisbon: 1 area to avoid at night", CityAreas.cardTitle(look.copy(areas = look.areas.take(1))))
        assertEquals("Tap a red area to see why and where it comes from.", CityAreas.cardNote(look))
        assertEquals("Looking up areas to avoid in Lisbon. The first time for a city, this can take a minute…", CityAreas.looking(lisbon))
        assertEquals("Intendente\n\nPickpockets reported.\n\nReported online · wikivoyage.org", CityAreas.about(look.areas[0]))
    }

    @Test fun areasAreDrawnAsRedZones() {
        val zone = CityAreas.zones(CityLook(lisbon, listOf(area("Intendente")))).single()
        assertEquals(ZoneLevel.Avoid, zone.level)
        assertEquals("Intendente", zone.name)
        assertEquals(22 to 5, zone.riskyFromHour to zone.riskyToHour)
        assertEquals(listOf("Pickpockets reported."), zone.reasons)
    }
}
