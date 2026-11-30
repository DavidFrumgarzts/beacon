package app.homeward

import app.homeward.device.GeoPoint
import app.homeward.features.safetymap.MapFit
import org.junit.Assert.*
import org.junit.Test

// The box the map shows for a walk grows taller by what Home's bars cover, so the walk stays in the free part.
class MapFitTest {
    private val walk = listOf(GeoPoint(41.89, -87.64), GeoPoint(41.90, -87.62))

    @Test fun noBarsOnlyTheMargin() {
        val box = MapFit.box(walk, heightPx = 2000, topCoveredPx = 0, bottomCoveredPx = 0, margin = 1.0)
        assertEquals(41.90, box.north, 1e-9); assertEquals(41.89, box.south, 1e-9)
        assertEquals(-87.62, box.east, 1e-9); assertEquals(-87.64, box.west, 1e-9)
    }

    @Test fun barsMakeItTallerNotWider() {
        // Half the screen is covered: the box is twice as tall around the same middle, and as wide as before.
        val box = MapFit.box(walk, heightPx = 2000, topCoveredPx = 400, bottomCoveredPx = 600, margin = 1.0)
        assertEquals(0.02, box.north - box.south, 1e-9)
        assertEquals(41.895, (box.north + box.south) / 2, 1e-9)
        assertEquals(0.02, box.east - box.west, 1e-9)
    }

    @Test fun neverGrowsWithoutLimit() {
        val box = MapFit.box(walk, heightPx = 1000, topCoveredPx = 600, bottomCoveredPx = 600, margin = 1.0)
        assertEquals(0.01 / 0.3, box.north - box.south, 1e-9)
        assertEquals(MapFit.box(walk, 0, 0, 0, 1.0), MapFit.box(walk, 2000, 0, 0, 1.0)) // height not known yet: as if nothing is covered
    }
}
