package app.homeward.features.cityareas

import android.content.Context
import android.util.Log
import app.homeward.device.GeoPoint
import app.homeward.features.safetypack.SafetyZone
import com.google.android.gms.tasks.Task
import com.google.firebase.Firebase
import com.google.firebase.auth.auth
import com.google.firebase.functions.FirebaseFunctions
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume

// Needs a connection once per city: the areas to avoid in the city she is in (and the city of the address she
// saved in setup), from the researchAreas function (the same as the website and the iPhone). Saved on the phone per
// city, so the map and walks use them with no signal. Asked again after 14 days; after a failed try, after an hour.
// Nothing is invented: only the server's areas are shown.
class HereAreas(context: Context) {
    @Serializable private data class Saved(val city: String, val savedAt: Long = 0, val triedAt: Long = 0, val areas: List<Area> = emptyList())
    @Serializable private data class Area(val name: String, val why: String, val fromHour: Int, val toHour: Int, val ring: List<List<Double>>)

    private val prefs = context.getSharedPreferences("beacon.hereareas", Context.MODE_PRIVATE)
    private val json = Json { ignoreUnknownKeys = true }
    private val busy = mutableSetOf<String>()

    private fun all(): List<Saved> = prefs.all.values.mapNotNull { v -> (v as? String)?.let { runCatching { json.decodeFromString<Saved>(it) }.getOrNull() } }

    // Every saved area within 20 km of her, as red zones for the map and the walks.
    fun zonesNear(here: GeoPoint?): List<SafetyZone> {
        here ?: return emptyList()
        return all().flatMap { it.areas }
            .filter { a -> a.ring.isNotEmpty() && here.metersTo(GeoPoint(a.ring[0][0], a.ring[0][1])) < 20_000 }
            .map { CityArea(it.name, it.why, it.fromHour, it.toHour, CityAreas.seen(it.ring), emptyList()) }
            .let { CityAreas.zones(CityLook(FoundCity("", "", here), it)) }
    }

    // The name and country of the city at this point (OpenStreetMap), or null.
    suspend fun cityAt(at: GeoPoint): Pair<String, String>? = withContext(Dispatchers.IO) {
        runCatching {
            val conn = URL("https://nominatim.openstreetmap.org/reverse?format=jsonv2&zoom=10&accept-language=en&lat=${at.lat}&lon=${at.lng}").openConnection() as HttpURLConnection
            conn.connectTimeout = 10_000; conn.readTimeout = 10_000
            conn.setRequestProperty("User-Agent", "Beacon")
            val a = Json.parseToJsonElement(conn.inputStream.bufferedReader().use { it.readText() }).jsonObject["address"]!!.jsonObject
            fun f(k: String) = a[k]?.jsonPrimitive?.content
            val name = f("city") ?: f("town") ?: f("village") ?: f("municipality") ?: f("county") ?: f("state")
            val country = f("country")
            if (name.isNullOrBlank() || country.isNullOrBlank()) null else name to country
        }.onFailure { Log.w(TAG, "City lookup failed: ${it.message}") }.getOrNull()
    }

    // Asks for the areas of the city at `at` if they aren't saved yet. Returns true when new areas were saved.
    suspend fun refresh(at: GeoPoint): Boolean {
        val (city, country) = cityAt(at) ?: return false
        val key = city.lowercase()
        val saved = prefs.getString(key, null)?.let { runCatching { json.decodeFromString<Saved>(it) }.getOrNull() }
        val now = System.currentTimeMillis()
        if (saved != null && now - saved.savedAt < 14 * DAY) return false
        if (saved != null && now - saved.triedAt < HOUR) return false
        if (!busy.add(key)) return false
        try {
            prefs.edit().putString(key, json.encodeToString(Saved(city, saved?.savedAt ?: 0, now, saved?.areas.orEmpty()))).apply()
            Log.i(TAG, "researchAreas: asking for $city, $country")
            val data = runCatching {
                if (Firebase.auth.currentUser == null) Firebase.auth.signInAnonymously().wait() ?: return false
                FirebaseFunctions.getInstance("us-central1").getHttpsCallable("researchAreas").apply { setTimeout(200, TimeUnit.SECONDS) }
                    .call(mapOf("city" to city, "country" to country)).wait()?.getData()
            }.onFailure { Log.w(TAG, "researchAreas failed: ${it.message}") }.getOrNull()
            val areas = CityAreas.parseAreas(data) ?: return false
            val partial = (data as? Map<*, *>)?.get("partial") == true
            val list = areas.map { Area(it.name, it.why, it.fromHour, it.toHour, it.ring) }
            prefs.edit().putString(key, json.encodeToString(Saved(city, if (partial) saved?.savedAt ?: 0 else now, now, list))).apply()
            Log.i(TAG, "researchAreas: ${list.size} areas for $city")
            return true
        } finally { busy.remove(key) }
    }

    private suspend fun <T> Task<T>.wait(): T? = suspendCancellableCoroutine { next ->
        addOnCompleteListener { task -> if (next.isActive) next.resume(if (task.isSuccessful) task.result else null) }
    }

    private companion object {
        const val TAG = "HereAreas"
        const val HOUR = 3_600_000L
        const val DAY = 86_400_000L
    }
}
