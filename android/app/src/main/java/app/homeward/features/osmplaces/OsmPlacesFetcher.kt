package app.homeward.features.osmplaces

import android.util.Log
import app.homeward.features.offlinemap.OfflineArea
import app.homeward.features.safetypack.SafePlace
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.concurrent.Callable
import java.util.concurrent.Executors

// Downloads REAL safe places (police, hospitals, pharmacies, gas stations) from OpenStreetMap
// for the city box, while online. Verified map data instead of AI guesses. Free (ODbL, credited).
// The public servers are slow and sometimes busy, so: long timeout, and every server is asked at once.
object OsmPlacesFetcher {
    private const val TAG = "OsmPlacesFetcher"
    private val SERVERS = listOf("https://overpass-api.de/api/interpreter", "https://maps.mail.ru/osm/tools/overpass/api/interpreter", "https://overpass.private.coffee/api/interpreter")

    // Blocking network call: run on Dispatchers.IO. Returns empty list if every server fails.
    fun fetch(box: OfflineArea.Box): List<SafePlace> =
        ask(OverpassQuery.safePlaces(box)) { OverpassParser.parse(it.bufferedReader().readText()) } ?: emptyList()

    // Blocking: run on Dispatchers.IO. Asks every server at once and takes the first real answer, as the website
    // does (one of the public servers is often busy or down); `read` turns an answer into what the caller needs
    // (null = not an answer). Null when every server fails. Also used for streets (walkroute/).
    // A round where every server is busy is common and short-lived, so it is tried once more before giving up.
    fun <T : Any> ask(query: String, read: (InputStream) -> T?): T? =
        askOnce(query, read) ?: run { Thread.sleep(2_000); askOnce(query, read) }

    // Blocking: run on Dispatchers.IO. One server after another, for big downloads nobody is waiting for (the streets
    // saved for later): three copies at once could be more than a small phone's memory holds.
    fun <T : Any> askInTurn(query: String, read: (InputStream) -> T?): T? {
        val body = "data=" + URLEncoder.encode(query, "UTF-8")
        return SERVERS.firstNotNullOfOrNull { server ->
            runCatching { post(server, body, read) }.onFailure { Log.w(TAG, "$server failed: ${it.message}") }.getOrNull()
        }
    }

    private fun <T : Any> askOnce(query: String, read: (InputStream) -> T?): T? {
        val body = "data=" + URLEncoder.encode(query, "UTF-8")
        val pool = Executors.newFixedThreadPool(SERVERS.size)
        return try {
            pool.invokeAny(SERVERS.map { server ->
                Callable {
                    runCatching { post(server, body, read) }
                        .onFailure { Log.w(TAG, "$server failed: ${it.message}") }
                        .getOrNull() ?: throw IllegalStateException("no answer from $server")
                }
            })
        } catch (e: Exception) { null } finally { pool.shutdownNow() }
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
