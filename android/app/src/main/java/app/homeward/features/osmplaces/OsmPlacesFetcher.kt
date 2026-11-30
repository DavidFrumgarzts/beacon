package app.homeward.features.osmplaces

import android.util.Log
import app.homeward.features.offlinemap.OfflineArea
import app.homeward.features.safetypack.SafePlace
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

// Downloads REAL safe places (police, hospitals, pharmacies, gas stations) from OpenStreetMap
// for the city box, while online. Verified map data instead of AI guesses. Free (ODbL, credited).
// The public servers are slow and sometimes busy, so: long timeout, then a backup server.
object OsmPlacesFetcher {
    private const val TAG = "OsmPlacesFetcher"
    private val SERVERS = listOf("https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter")

    // Blocking network call: run on Dispatchers.IO. Returns empty list if every server fails.
    fun fetch(box: OfflineArea.Box): List<SafePlace> =
        ask(OverpassQuery.safePlaces(box)) { OverpassParser.parse(it.bufferedReader().readText()) } ?: emptyList()

    // Blocking: run on Dispatchers.IO. Asks each server in turn; `read` turns its answer into what the caller
    // needs (null = not an answer). Null when every server fails. Also used for streets (walkroute/).
    fun <T : Any> ask(query: String, read: (InputStream) -> T?): T? {
        val body = "data=" + URLEncoder.encode(query, "UTF-8")
        for (server in SERVERS) {
            val result = runCatching { post(server, body, read) }
            result.onFailure { Log.w(TAG, "$server failed: ${it.message}") }
            result.getOrNull()?.let { return it }
        }
        return null
    }

    private fun <T> post(server: String, body: String, read: (InputStream) -> T): T {
        val conn = URL(server).openConnection() as HttpURLConnection
        conn.requestMethod = "POST"
        conn.connectTimeout = 15_000
        conn.readTimeout = 60_000
        conn.doOutput = true
        conn.setRequestProperty("User-Agent", "Homeward-safety-app (hackathon)") // required by their usage policy
        conn.outputStream.use { it.write(body.toByteArray()) }
        check(conn.responseCode == 200) { "HTTP ${conn.responseCode}" }
        return conn.inputStream.use(read)
    }
}
