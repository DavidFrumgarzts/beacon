package app.homeward.device

import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

// NO AI, needs a connection: finds a place by its name or address on OpenStreetMap (Nominatim).
// Only the words searched for are sent, nothing about her. Returns their raw answer (jsonv2, first hit, with
// address details); the callers read it (cityareas/CityAreas.parseCity, stay/StayPlaces.parse).
object MapSearch {
    // Blocking: run on Dispatchers.IO. Throws when the search can't be reached.
    fun search(words: String): String {
        val url = "https://nominatim.openstreetmap.org/search?format=jsonv2&limit=1&addressdetails=1&accept-language=en&q=" + URLEncoder.encode(words, "UTF-8")
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.connectTimeout = 10_000
        conn.readTimeout = 10_000
        conn.setRequestProperty("User-Agent", "Beacon") // required by their usage policy; nothing about her
        check(conn.responseCode == 200) { "HTTP ${conn.responseCode}" }
        return conn.inputStream.bufferedReader().use { it.readText() }
    }
}
