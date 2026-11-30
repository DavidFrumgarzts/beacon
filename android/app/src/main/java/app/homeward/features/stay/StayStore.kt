package app.homeward.features.stay

import android.content.Context
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.io.File

// Saves the place she is staying as a small JSON file on the phone (nothing is sent anywhere).
// Home's street map reads it to show her pin, with or without a connection.
class StayStore(context: Context) {
    private val file = File(context.filesDir, "stay_place.json")
    private val json = Json { ignoreUnknownKeys = true }

    // The place, for the screens that must follow a change (Home's house, pin and More). Null until she has saved one.
    private val _place by lazy { MutableStateFlow(load()) }
    val place: StateFlow<StayPlace?> get() = _place

    fun save(place: StayPlace) { file.writeText(json.encodeToString(place)); _place.value = place }

    fun load(): StayPlace? = runCatching { json.decodeFromString<StayPlace>(file.readText()) }.getOrNull()
}
