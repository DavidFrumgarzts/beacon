package app.homeward

import app.homeward.design.HomewardColors
import app.homeward.features.onboarding.IntroLayer
import app.homeward.features.onboarding.IntroNeed
import app.homeward.features.onboarding.IntroPages
import org.junit.Assert.*
import org.junit.Test

// Checks the four intro screens: their order and words, the tints (red only for SOS), the layers and how they move,
// and what each screen asks for.
class IntroPagesTest {
    @Test fun fourPagesInOrder() {
        assertEquals(listOf("1_walk", "2_nosignal", "4_sos", "3_people"), IntroPages.all.map { it.art })
        assertEquals(
            listOf("Walk back\nthe safe way", "Help that works\nwith no signal", "One hold\nsends your SOS", "Your people can\ncheck on you"),
            IntroPages.all.map { it.title },
        )
        IntroPages.all.forEach { assertEquals(2, it.title.lines().size); assertTrue(it.text.isNotBlank()); assertTrue(it.description.isNotBlank()) }
    }

    @Test fun tintsAndShapes() {
        assertEquals(listOf(HomewardColors.PrimaryTint, HomewardColors.AmberTint, HomewardColors.RedTint, HomewardColors.GreenTint), IntroPages.all.map { it.tint })
        assertEquals(listOf(HomewardColors.PrimaryShape, HomewardColors.AmberShape, HomewardColors.RedShape, HomewardColors.GreenShape), IntroPages.all.map { it.shape })
    }

    @Test fun redOnlyOnTheSosScreen() {
        val sos = IntroPages.all.single { it.art == "4_sos" }
        assertEquals(HomewardColors.RedTint, sos.tint)
        assertEquals(HomewardColors.RedShape, sos.shape)
        (IntroPages.all - sos).forEach { assertNotEquals(HomewardColors.RedTint, it.tint); assertNotEquals(HomewardColors.RedShape, it.shape) }
    }

    @Test fun familyScreenHasNoTraveler() {
        assertEquals("3_people", IntroPages.all[3].art)
        assertEquals(listOf(IntroLayer.Objects, IntroLayer.People), IntroPages.all[3].layers)
        listOf(0, 1, 2).forEach { assertEquals(listOf(IntroLayer.Objects, IntroLayer.People, IntroLayer.Traveler), IntroPages.all[it].layers) }
    }

    @Test fun firstScreenAsksForLocation() {
        assertEquals("Allow location", IntroPages.all.first().ask)
        assertEquals(IntroNeed.Location, IntroPages.all.first().needs)
    }

    @Test fun lastScreenLeadsToPeople() {
        assertEquals("Add your people", IntroPages.all.last().ask)
        assertEquals(IntroNeed.People, IntroPages.all.last().needs)
    }

    @Test fun middleScreensAskNothing() = IntroPages.all.subList(1, 3).forEach { assertNull(it.ask); assertNull(it.needs) }

    @Test fun layerSpeeds() {
        assertEquals(0f, IntroLayer.Objects.speed, 0f)
        assertEquals(0.22f, IntroLayer.People.speed, 0f)
        assertEquals(0.42f, IntroLayer.Traveler.speed, 0f)
    }

    @Test fun layersSlideBySpeedAndOffset() {
        assertEquals(0f, IntroPages.slide(IntroLayer.Traveler, page = 1, position = 1f, screenWidth = 400f), 0.001f) // at rest nothing is moved
        assertEquals(0f, IntroPages.slide(IntroLayer.Objects, page = 1, position = 0.5f, screenWidth = 400f), 0.001f)
        assertEquals(44f, IntroPages.slide(IntroLayer.People, page = 1, position = 0.5f, screenWidth = 400f), 0.001f)
        assertEquals(-84f, IntroPages.slide(IntroLayer.Traveler, page = 0, position = 0.5f, screenWidth = 400f), 0.001f)
    }

    @Test fun backgroundBlendsBetweenTints() {
        assertEquals(HomewardColors.PrimaryTint, IntroPages.tintAt(0f))
        assertEquals(HomewardColors.RedTint, IntroPages.tintAt(2f))
        assertEquals(HomewardColors.GreenTint, IntroPages.tintAt(3f))
        assertEquals(HomewardColors.GreenTint, IntroPages.tintAt(3.4f)) // past the end stays on the last tint
        val half = IntroPages.tintAt(0.5f)
        assertEquals((HomewardColors.PrimaryTint.red + HomewardColors.AmberTint.red) / 2, half.red, 0.01f)
        assertEquals((HomewardColors.PrimaryTint.blue + HomewardColors.AmberTint.blue) / 2, half.blue, 0.01f)
    }

    @Test fun pictureShowsOnceAnyOfItIsInView() {
        assertTrue(IntroPages.inView(page = 0, position = 0f))
        assertFalse(IntroPages.inView(page = 1, position = 0f))
        assertTrue(IntroPages.inView(page = 1, position = 0.1f))
    }

    @Test fun layersFadeInOneAfterAnother() = assertEquals(listOf(0, 120, 240), IntroLayer.entries.map { it.fadeDelayMs })
}
