package app.homeward.device

import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

// NO AI, needs a connection: finds a place by its name or address on OpenStreetMap (Nominatim).
// Only the words searched for are sent, nothing about her. Returns their raw answer (jsonv2, first hit, with
// address details); the callers read it (cityareas/CityAreas.parseCity, stay/StayPlaces.parse, walkroute/WalkTo.parsePlace).
// With `near` (a place to walk to), results around her come first; nearOnly = nothing outside that box (about 25 km each way).
object MapSearch {
    // Blocking: run on Dispatchers.IO. Throws when the search can't be reached.
    fun search(words: String, near: GeoPoint? = null, nearOnly: Boolean = false): String {
        val d = 0.25
        val box = near?.let { "&viewbox=${it.lng - d},${it.lat + d},${it.lng + d},${it.lat - d}" + if (nearOnly) "&bounded=1" else "" }.orEmpty()
        val url = "https://nominatim.openstreetmap.org/search?format=jsonv2&limit=1&addressdetails=1&accept-language=en$box&q=" + URLEncoder.encode(words, "UTF-8")
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.connectTimeout = 10_000
        conn.readTimeout = 10_000
        conn.setRequestProperty("User-Agent", "Beacon") // required by their usage policy; nothing about her
        check(conn.responseCode == 200) { "HTTP ${conn.responseCode}" }
        return conn.inputStream.bufferedReader().use { it.readText() }
    }
}
