package app.homeward.features.cityareas

import android.util.Log
import app.homeward.app.AppServices
import app.homeward.device.MapSearch
import com.google.firebase.Firebase
import com.google.firebase.auth.auth
import com.google.firebase.functions.FirebaseFunctions
import com.google.android.gms.tasks.Task
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume

// NO AI ON THE PHONE, needs a connection: looks up another city's areas to avoid at night.
// 1. Finds the city she named on OpenStreetMap (Nominatim, device/MapSearch.kt; only the city's name is sent).
// 2. Asks the researchAreas function (default Firebase project, us-central1; anonymous sign-in + App Check).
//    The server reads travel advice and local reports and caches the answer for everyone. A city nobody has
//    opened before can take up to 3 minutes.
// Never throws. Every step returns null when it can't run (offline, Firebase missing, city not found, call
// failed), and Ask Beacon then answers as usual. Nothing here invents an area.
object CityAreaLookup {
    private const val TAG = "CityAreaLookup"
    private val found = mutableMapOf<String, CityLook>() // kept while the app is open, for "Show … on the map"

    // The look Ask Beacon offered under this city name, for Home's map.
    fun saved(cityName: String): CityLook? = found[cityName.lowercase()]

    // The other city this question is about, or null (not about a city's areas, offline, not found, or the city she is in).
    suspend fun cityFor(question: String): FoundCity? {
        val named = CityAreas.cityAsked(question) ?: return null
        if (!AppServices.network.hasInternet()) return null
        val city = withContext(Dispatchers.IO) { runCatching { CityAreas.parseCity(MapSearch.search(named)) }.onFailure { Log.w(TAG, "City search failed: ${it.message}") }.getOrNull() }
        return city?.takeIf { !it.name.equals(AppServices.packStore.load().city, ignoreCase = true) }
    }

    // That city's areas to avoid, or null when the lookup couldn't run.
    suspend fun look(city: FoundCity): CityLook? {
        val data = runCatching {
            if (Firebase.auth.currentUser == null) Firebase.auth.signInAnonymously().wait() ?: return null
            FirebaseFunctions.getInstance("us-central1").getHttpsCallable("researchAreas").apply { setTimeout(200, TimeUnit.SECONDS) }
                .call(mapOf("city" to city.name, "country" to city.country)).wait()?.getData()
        }.onFailure { Log.w(TAG, "researchAreas failed: ${it.message}") }.getOrNull()
        val areas = CityAreas.parseAreas(data) ?: return null
        return CityLook(city, CityAreas.near(city, areas)).also { found[city.name.lowercase()] = it }
    }

    // Waits for a Firebase call; null when it failed.
    private suspend fun <T> Task<T>.wait(): T? = suspendCancellableCoroutine { next ->
        addOnCompleteListener { task ->
            if (!task.isSuccessful) Log.w(TAG, "Firebase call failed: ${task.exception?.message}")
            if (next.isActive) next.resume(if (task.isSuccessful) task.result else null)
        }
    }
}
