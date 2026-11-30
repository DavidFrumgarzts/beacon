package app.homeward.testmode

import android.content.Context
import android.os.Build

// DEBUG BUILDS ONLY (this file is in app/src/debug; release builds get the one in app/src/release).
// Test mode: no push alert is sent, so the SOS screens can be checked safely. On by default on an emulator, off on a
// real phone. The choice is saved in preferences (`fake_sms`, its old name) and can be flipped with setOn.
object TestMode {
    const val AVAILABLE = true

    fun isOn(context: Context): Boolean = prefs(context).getBoolean("fake_sms", isEmulator())
    fun setOn(context: Context, on: Boolean) = prefs(context).edit().putBoolean("fake_sms", on).apply()

    private fun prefs(context: Context) = context.getSharedPreferences("test_mode", Context.MODE_PRIVATE)

    private fun isEmulator(): Boolean =
        Build.FINGERPRINT.contains("generic") || Build.FINGERPRINT.contains("emulator") || Build.MODEL.contains("sdk_gphone") ||
            Build.HARDWARE.contains("ranchu") || Build.HARDWARE.contains("goldfish")
}
