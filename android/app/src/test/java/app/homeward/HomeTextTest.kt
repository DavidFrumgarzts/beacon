package app.homeward

import app.homeward.features.home.HomeDrawer
import app.homeward.features.home.HomeText
import app.homeward.features.safetypack.DemoRioPack
import app.homeward.features.safetypack.ZoneLevel
import org.junit.Assert.*
import org.junit.Test

// Home's small rules: one drawer at a time over the bar, and the plain lines it shows.
class HomeTextTest {
    @Test fun sameTabClosesOtherTabReplaces() {
        assertEquals(HomeDrawer.Help, HomeDrawer.None.tap(HomeDrawer.Help))
        assertEquals(HomeDrawer.None, HomeDrawer.Help.tap(HomeDrawer.Help))
        assertEquals(HomeDrawer.More, HomeDrawer.Help.tap(HomeDrawer.More))
    }

    @Test fun placeLineSaysKindAndHours() {
        val place = DemoRioPack.pack.safePlaces.first()
        assertEquals("Police · open 24 hours", HomeText.placeLine(place.copy(kind = "police", open24h = true)))
        assertEquals("Gas station · open now", HomeText.placeLine(place.copy(kind = "gas station", open24h = false)))
        assertEquals("Open now", HomeText.placeLine(place.copy(kind = "", open24h = false)))
    }

    @Test fun theMapKeyNamesOnlyWhatIsDrawn() {
        val zone = DemoRioPack.pack.zones.first()
        assertEquals(emptyList<ZoneLevel>(), HomeText.legend(listOf(zone.copy(level = ZoneLevel.Safer))))
        assertEquals(listOf(ZoneLevel.Careful), HomeText.legend(listOf(zone.copy(level = ZoneLevel.Careful))))
        assertEquals(listOf(ZoneLevel.Avoid, ZoneLevel.Careful), HomeText.legend(listOf(zone.copy(level = ZoneLevel.Careful), zone.copy(level = ZoneLevel.Avoid))))
    }

    @Test fun locationHintOnlyWhileNotLocated() {
        assertEquals("Turn on location so Beacon knows which city you're in.", HomeText.locationHint(allowed = false, located = false))
        assertEquals("Finding where you are…", HomeText.locationHint(allowed = true, located = false))
        assertNull(HomeText.locationHint(allowed = true, located = true))
    }
}
