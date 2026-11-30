package app.homeward.device

import kotlin.math.abs
import kotlin.math.atan2

// PURE LOGIC: the compass heading out of the phone's rotation matrix. Tested in CompassMathTest.
object CompassMath {
    const val STEP = 2f // degrees: smaller changes are the sensor's shake

    // `m` is Android's 3x3 matrix (phone to world; the world's x is east, y is north). The way she faces is where the
    // top of the phone and its back point together, so it works with the phone flat, tilted or upright.
    // `declination` turns the needle's north into true north.
    fun heading(m: FloatArray, declination: Float = 0f): Float {
        val east = (m[1] - m[2]).toDouble()
        val north = (m[4] - m[5]).toDouble()
        return ((Math.toDegrees(atan2(east, north)) + declination + 720) % 360).toFloat()
    }

    // Did it turn enough to redraw? Across north too (359 to 1 is 2 degrees, not 358).
    fun turned(before: Float?, now: Float): Boolean {
        before ?: return true
        val d = abs(now - before) % 360
        return minOf(d, 360 - d) >= STEP
    }
}
