package app.homeward.features.watch

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

// Her choice on the People screen: are the automatic alerts paused? SOS, "it's over" and "I'm OK" never are.
class AlertPause(context: Context) {
    private val prefs = context.getSharedPreferences("alert_pause", Context.MODE_PRIVATE)
    private val _paused = MutableStateFlow(prefs.getBoolean("paused", false))
    val paused: StateFlow<Boolean> = _paused

    fun set(paused: Boolean) { prefs.edit().putBoolean("paused", paused).apply(); _paused.value = paused }
}
