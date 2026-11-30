package app.homeward.device

import android.content.Context
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.view.Surface
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.conflate

// Which way she faces, from the phone's own compass (works with no signal). A phone without one has none, and the
// walking view then turns with her GPS movement instead. The sensor is on only while somebody is listening.
class Compass(private val context: Context) {
    private val sensors get() = context.getSystemService(SensorManager::class.java)
    private val sensor get() = sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)

    val exists: Boolean get() = sensor != null

    // Degrees clockwise from true north, at most 10 a second and only when it changed by 2 degrees or more.
    // `rotation` = how the screen is turned (Surface.ROTATION_…); `near` = where she is, to correct the needle.
    fun headings(rotation: () -> Int, near: () -> GeoPoint?): Flow<Float> = callbackFlow {
        var last: Float? = null
        var lastAt = 0L
        val listener = object : SensorEventListener {
            private val raw = FloatArray(9)
            private val turned = FloatArray(9)
            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
            override fun onSensorChanged(event: SensorEvent) {
                val now = System.currentTimeMillis()
                if (now - lastAt < 100) return
                SensorManager.getRotationMatrixFromVector(raw, event.values)
                val (x, y) = when (rotation()) {
                    Surface.ROTATION_90 -> SensorManager.AXIS_Y to SensorManager.AXIS_MINUS_X
                    Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_MINUS_Y
                    Surface.ROTATION_270 -> SensorManager.AXIS_MINUS_Y to SensorManager.AXIS_X
                    else -> SensorManager.AXIS_X to SensorManager.AXIS_Y
                }
                if (!SensorManager.remapCoordinateSystem(raw, x, y, turned)) return
                val off = near()?.let { GeomagneticField(it.lat.toFloat(), it.lng.toFloat(), 0f, now).declination } ?: 0f
                val heading = CompassMath.heading(turned, off)
                if (!CompassMath.turned(last, heading)) return
                last = heading; lastAt = now
                trySend(heading)
            }
        }
        sensor?.let { sensors.registerListener(listener, it, SensorManager.SENSOR_DELAY_UI) }
        awaitClose { sensors.unregisterListener(listener) }
    }.conflate()
}
