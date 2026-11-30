package app.homeward.features.walkroute

import app.homeward.device.GeoPoint
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.decodeFromStream
import kotlinx.serialization.json.encodeToStream
import java.io.File
import java.util.UUID

// The saved streets as files, one per area, off the main thread and one thing at a time (SavedStreets decides what
// is saved and used). In a folder Android doesn't back up: they can be downloaded again. Never throws.
// No Android here; tested in SavedStreetsTest.
@OptIn(ExperimentalSerializationApi::class)
class StreetStore(private val folder: File) {
    private val json = Json { ignoreUnknownKeys = true }
    private val one = Mutex()
    private val index get() = File(folder, "index.json")
    private fun file(area: SavedStreets.Area) = File(folder, area.id + ".json")

    suspend fun areas(): List<SavedStreets.Area> = withContext(Dispatchers.IO) { one.withLock { read() } }

    // False when the phone couldn't save it.
    suspend fun save(ways: List<StreetWay>, box: List<Double>, now: Long, keep: List<GeoPoint>): Boolean = withContext(Dispatchers.IO) {
        one.withLock {
            runCatching {
                folder.mkdirs()
                val new = SavedStreets.Area(UUID.randomUUID().toString(), box, now)
                val slim = SavedStreets.slim(ways)
                replace(file(new)) { out -> out.outputStream().buffered().use { json.encodeToStream(slim, it) } }
                val (replaced, kept) = read().partition { SavedStreets.replaces(box, it.box) }
                val all = kept + new
                val dropped = SavedStreets.toDrop(all, keep)
                val left = json.encodeToString(all - dropped.toSet())
                replace(index) { it.writeText(left) }
                (replaced + dropped).forEach { file(it).delete() }
            }.isSuccess
        }
    }

    // The walk on the saved streets, or null when they don't cover it or don't connect it.
    suspend fun walk(from: GeoPoint, to: GeoPoint, avoid: List<List<List<Double>>>): Pair<WalkRoute, WalkRoute?>? {
        val ways = withContext(Dispatchers.IO) {
            one.withLock {
                SavedStreets.areas(from, to, read())?.flatMap { area ->
                    runCatching { file(area).inputStream().buffered().use { json.decodeFromStream<List<StreetWay>>(it) } }.getOrDefault(emptyList())
                }
            }
        } ?: return null
        return withContext(Dispatchers.Default) { runCatching { SavedStreets.walk(ways, from, to, avoid) }.getOrNull() }
    }

    private fun read(): List<SavedStreets.Area> = runCatching { json.decodeFromString<List<SavedStreets.Area>>(index.readText()) }.getOrDefault(emptyList())

    // Written to the side first, so a phone that turns off half way keeps the old file.
    private fun replace(to: File, write: (File) -> Unit) {
        val side = File(folder, to.name + ".new")
        write(side)
        if (!side.renameTo(to)) { side.delete(); error("Couldn't save ${to.name}") }
    }
}
