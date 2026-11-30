package app.homeward.features.cityareas

import app.homeward.device.GeoPoint
import app.homeward.features.safetypack.SafetyZone
import app.homeward.features.safetypack.ZoneLevel
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.math.cos
import kotlin.math.roundToLong
import kotlin.math.sin

// PURE LOGIC, no AI: another city's areas to avoid at night, for checking a place before booking a hotel there.
// Which city a question names, reading the map search and the researchAreas answer, which areas count as
// that city's, and the words Ask Beacon and Home say. Same rules and wording as the website
// (web/js/arearesearch.js, web/js/areas.js, web/live/js/app.js). Tested in CityAreasTest.

// One area to avoid, as the server sent it. `ring` is [[lat, lng], ...]; `sources` are the sites it comes from.
data class CityArea(val name: String, val why: String, val fromHour: Int, val toHour: Int, val ring: List<List<Double>>, val sources: List<String>)

// A city found on the map: its name, country and center.
data class FoundCity(val name: String, val country: String, val at: GeoPoint)

// A city she asked about, with its areas (already limited to the ones within 20 km of it).
data class CityLook(val city: FoundCity, val areas: List<CityArea>)

object CityAreas {
    private val ABOUT_AREAS = Regex("""danger|unsafe|safe|avoid|red (zone|area)|sketchy|bad (area|neighbou?rhood|part)|\bareas?\b|neighbou?rhoods?|where (not )?to stay|hotel""", RegexOption.IGNORE_CASE)
    private val AFTER_A_PLACE_WORD = Regex("""^.*\b(?:in|of|for|around|near)\s+([\p{L}][\p{L}\s.'-]{1,40})$""")
    private val IS_IT_SAFE = Regex("""^(?:is|are)\s+([\p{L}][\p{L}\s.'-]{1,40}?)\s+(?:safe|dangerous|unsafe)\b""", RegexOption.IGNORE_CASE)
    private val NOT_A_PLACE = Regex("""^(a|an|the|my|this|that|it|here|there|town|me|us|general|an? emergency)\b""", RegexOption.IGNORE_CASE)

    // "Show me the dangerous areas in Lisbon", "is Naples safe?", "where not to stay in Rome": the city she names,
    // or null when the question isn't about another place's areas.
    fun cityAsked(text: String): String? {
        val t = text.trim().replace(Regex("""[?.!]+$"""), "")
            .replace(Regex("""\s+(on|in) (the|a) map$""", RegexOption.IGNORE_CASE), "")
            .replace(Regex("""\s+(at night|tonight|now|please)$""", RegexOption.IGNORE_CASE), "")
        if (!ABOUT_AREAS.containsMatchIn(t)) return null
        val match = AFTER_A_PLACE_WORD.find(t) ?: IS_IT_SAFE.find(t) ?: return null
        val name = match.groupValues[1].trim().replace(Regex("""^(the city of|downtown|central)\s+""", RegexOption.IGNORE_CASE), "")
        if (name.isEmpty() || ABOUT_AREAS.containsMatchIn(name) || NOT_A_PLACE.containsMatchIn(name)) return null
        return name
    }

    // The first result of the OpenStreetMap search (Nominatim, jsonv2 with address details), or null when it
    // isn't a city, town or village with a country.
    fun parseCity(json: String): FoundCity? = runCatching {
        val hit = Json.parseToJsonElement(json).jsonArray.firstOrNull()?.jsonObject ?: return null
        fun JsonObject.text(key: String) = (this[key] as? kotlinx.serialization.json.JsonPrimitive)?.contentOrNull?.takeIf { it.isNotBlank() }
        val address = hit["address"]?.jsonObject ?: return null
        val country = address.text("country") ?: return null
        val kind = hit.text("addresstype") ?: hit.text("type") ?: return null
        if (kind !in setOf("city", "town", "village", "municipality", "borough", "suburb", "administrative")) return null
        val name = address.text("city") ?: address.text("town") ?: address.text("village") ?: address.text("municipality") ?: hit.text("name") ?: return null
        FoundCity(name, country, GeoPoint(hit["lat"]!!.jsonPrimitive.content.toDouble(), hit["lon"]!!.jsonPrimitive.content.toDouble()))
    }.getOrNull()

    // The researchAreas answer ({ areas: [{ name, why, fromHour, toHour, ring, sources: [{ url, site }] }], partial }),
    // or null when it isn't one. An area with no name or fewer than 3 corners is left out: nothing is made up.
    // A partial answer with no areas means the research didn't run, so that is null too.
    fun parseAreas(data: Any?): List<CityArea>? {
        val map = data as? Map<*, *> ?: return null
        val list = map["areas"] as? List<*> ?: return null
        val areas = list.mapNotNull { item ->
            val a = item as? Map<*, *> ?: return@mapNotNull null
            val name = (a["name"] as? String)?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
            val ring = (a["ring"] as? List<*>).orEmpty().mapNotNull { p ->
                val pair = (p as? List<*>)?.map { (it as? Number)?.toDouble() }
                if (pair != null && pair.size >= 2 && pair[0] != null && pair[1] != null) listOf(pair[0]!!, pair[1]!!) else null
            }
            if (ring.size < 3) return@mapNotNull null
            val sources = (a["sources"] as? List<*>).orEmpty().mapNotNull { s -> ((s as? Map<*, *>)?.get("site") as? String)?.takeIf { it.isNotBlank() } }
            CityArea(name, a["why"] as? String ?: "", (a["fromHour"] as? Number)?.toInt() ?: 0, (a["toHour"] as? Number)?.toInt() ?: 24, ring, sources.distinct())
        }
        return if (areas.isEmpty() && map["partial"] == true) null else areas
    }

    // A street corner or one address comes back from the map search as a shape a few metres wide: too small to
    // see on the map. Anything under 100 m across becomes an eight-sided area 120 m around its middle.
    fun seen(ring: List<List<Double>>): List<List<Double>> {
        val lat = ring.sumOf { it[0] } / ring.size
        val lng = ring.sumOf { it[1] } / ring.size
        val middle = GeoPoint(lat, lng)
        if (ring.maxOf { middle.metersTo(GeoPoint(it[0], it[1])) } >= 50) return ring
        val dLat = 120 / 110540.0
        val dLng = 120 / (111320 * cos(Math.toRadians(lat)))
        fun six(x: Double) = (x * 1e6).roundToLong() / 1e6
        return List(8) { i -> val t = i * Math.PI / 4; listOf(six(lat + dLat * cos(t)), six(lng + dLng * sin(t))) }
    }

    // The areas of a city she is only looking at: the ones within 20 km of its center, big enough to see
    // (a name the map search put in another town stays out).
    fun near(city: FoundCity, areas: List<CityArea>): List<CityArea> =
        areas.map { it.copy(ring = seen(it.ring)) }.filter { city.at.metersTo(GeoPoint(it.ring[0][0], it.ring[0][1])) < 20_000 }

    // The line shown in the chat while the lookup runs.
    fun looking(city: FoundCity) = "Looking up areas to avoid in ${city.name}. The first time for a city, this can take a minute…"

    // Ask Beacon's answer: up to six names, or plainly that none were found.
    fun answer(look: CityLook): String {
        val (city, areas) = look
        if (areas.isEmpty()) return "I found no areas to avoid named for ${city.name}, ${city.country} in travel advice or reports. That doesn't mean everywhere there is safe: ask your hotel which streets to skip at night."
        return "${count(areas.size)} to avoid at night in ${city.name}, ${city.country}: ${areas.take(6).joinToString("; ") { it.name }}${if (areas.size > 6) "; and more" else ""}. " +
            "From travel advice and local reports; open the map to see where they are."
    }

    // The card on Home: its title and the line under it.
    fun cardTitle(look: CityLook) = "${look.city.name}: ${if (look.areas.isEmpty()) "no areas" else count(look.areas.size)} to avoid at night"
    fun cardNote(look: CityLook) =
        if (look.areas.isEmpty()) "None named in travel advice or reports. That doesn't mean everywhere is safe." else "Tap a red area to see why and where it comes from."

    const val REPORTED = "Reported online"

    // What a tap on a red area shows, as one text: its name, why, and the sites it comes from (CityAreaDetails).
    fun about(area: CityArea): String =
        listOfNotNull(area.name, area.why.takeIf { it.isNotBlank() }, REPORTED + area.sources.joinToString("") { " · $it" }).joinToString("\n\n")

    // The areas as red zones, so the map draws them the same way as the saved pack's.
    fun zones(look: CityLook): List<SafetyZone> =
        look.areas.map { SafetyZone(it.name, ZoneLevel.Avoid, it.ring, it.fromHour, it.toHour, listOfNotNull(it.why.takeIf { w -> w.isNotBlank() })) }

    private fun count(n: Int) = "$n ${if (n == 1) "area" else "areas"}"
}
