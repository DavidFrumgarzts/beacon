package app.homeward

import app.homeward.device.CompassMath
import org.junit.Assert.*
import org.junit.Test

// Android's matrix turns the phone's x, y (top) and z (out of the screen) into east, north and up, one per row.
class CompassMathTest {
    private val flatNorth = floatArrayOf(1f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 1f)
    private val flatEast = floatArrayOf(0f, 1f, 0f, -1f, 0f, 0f, 0f, 0f, 1f)       // the top points east
    private val uprightNorth = floatArrayOf(1f, 0f, 0f, 0f, 0f, -1f, 0f, 1f, 0f)   // the top points up, the back north

    @Test fun theWayShePointsThePhone() {
        assertEquals(0f, CompassMath.heading(flatNorth), 0.01f)
        assertEquals(90f, CompassMath.heading(flatEast), 0.01f)
        assertEquals(0f, CompassMath.heading(uprightNorth), 0.01f)
    }

    @Test fun trueNorthNotTheNeedles() {
        assertEquals(80f, CompassMath.heading(flatEast, -10f), 0.01f)
        assertEquals(350f, CompassMath.heading(flatNorth, -10f), 0.01f)
    }

    @Test fun smallShakesAreIgnoredAcrossNorthToo() {
        assertTrue(CompassMath.turned(null, 5f))
        assertFalse(CompassMath.turned(5f, 6f))
        assertTrue(CompassMath.turned(5f, 8f))
        assertFalse(CompassMath.turned(359.5f, 0.5f))
        assertTrue(CompassMath.turned(359f, 2f))
    }
}
