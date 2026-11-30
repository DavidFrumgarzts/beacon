package app.homeward.features.nearhelp

import android.content.Context
import android.telephony.TelephonyManager
import app.homeward.device.GeoPoint
import app.homeward.features.osmplaces.OsmPlacesFetcher
import app.homeward.features.safetypack.SafePlace
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File

// Real places to get help around where she IS (police, hospitals, pharmacies, gas stations from OpenStreetMap,
// the same free search the pack uses for its city), for when she is far from the saved pack's city.
// Found once while online, then kept on the phone, so "Help near you" still has them with no signal. No AI.
class NearbyPlacesStore(private val context: Context, private val hasInternet: () -> Boolean) {
    @Serializable
    private data class Saved(val lat: Double, val lng: Double, val places: List<SafePlace>)

    private val file = File(context.filesDir, "nearby_places.json")
    private val json = Json { ignoreUnknownKeys = true }
    @Volatile private var memory: Saved? = null

    // What is already on the phone for about here (within 1.5 km of where it was searched). Empty when nothing is.
    fun saved(here: GeoPoint): List<SafePlace> {
        val s = memory ?: runCatching { json.decodeFromString<Saved>(file.readText()) }.getOrNull()?.also { memory = it } ?: return emptyList()
        return if (GeoPoint(s.lat, s.lng).metersTo(here) <= REUSE_M) s.places else emptyList()
    }

    // The same, searching OpenStreetMap first when nothing is saved for here and the phone is online.
    suspend fun around(here: GeoPoint): List<SafePlace> = withContext(Dispatchers.IO) {
        saved(here).ifEmpty {
            if (!hasInternet()) return@ifEmpty emptyList()
            val found = OsmPlacesFetcher.fetch(NearHelp.box(here)).sortedBy { here.metersTo(GeoPoint(it.lat, it.lng)) }.take(MAX)
            if (found.isNotEmpty()) { val s = Saved(here.lat, here.lng, found); memory = s; runCatching { file.writeText(json.encodeToString(s)) } }
            found
        }
    }

    // The country the phone's mobile network is in ("us"), known with no data connection. "" when the phone can't say.
    fun countryCode(): String =
        runCatching { (context.getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager).networkCountryIso.orEmpty().lowercase() }.getOrDefault("")

    private companion object {
        const val REUSE_M = 1_500.0
        const val MAX = 60
    }
}
