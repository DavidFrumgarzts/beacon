package app.homeward.testmode

import android.content.Context

// RELEASE BUILDS: there is no test mode. Alerts are always really sent.
// (Debug builds compile app/src/debug/.../TestMode.kt instead.)
object TestMode {
    const val AVAILABLE = false

    @Suppress("UNUSED_PARAMETER") fun isOn(context: Context): Boolean = false
}
