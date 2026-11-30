package app.homeward.features.stay

import app.homeward.device.GeoPoint
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject

// PURE LOGIC, no AI: the place she is staying (her home or her hotel), as she typed it in onboarding
// ("Where are you staying?"), with where OpenStreetMap found it. Tested in StayPlaceTest.
@Serializable
data class StayPlace(
    val name: String,        // the address as she typed it
    val lat: Double,
    val lng: Double,
    val countryCode: String, // two letters, lower case ("pt"); "" when the map didn't say
    val savedAt: Long,       // when it was saved, in milliseconds
) {
    val at: GeoPoint get() = GeoPoint(lat, lng)
}

// What happened to the address she typed: the one line shown under the field, and its description (`about`),
// which opens when she taps the line. An error is never a description.
enum class StayResult(val message: String, val about: String? = null) {
    Saved("Saved.", about = "Beacon will use it as the place you are staying."),
    NotFound("Beacon couldn't find that address on the map. Try adding the city and country."),
    NoConnection("Beacon needs a connection once to find the address."),
    NotSaved("Beacon found the address but couldn't save it on this phone. Try again."),
}

object StayPlaces {
    const val MAX_LENGTH = 200
    const val FINDING = "Finding your address on the map…" // shown while the search runs

    // What she typed, tidied: no spaces around it, at most 200 characters.
    fun typed(address: String): String = address.trim().take(MAX_LENGTH)

    // The first result of the OpenStreetMap search (Nominatim, jsonv2 with address details) as her place,
    // or null when nothing was found or the answer has no usable point. Nothing is made up.
    fun parse(json: String, address: String, now: Long): StayPlace? = runCatching {
        val name = typed(address).takeIf { it.isNotEmpty() } ?: return null
        val hit = Json.parseToJsonElement(json).jsonArray.firstOrNull()?.jsonObject ?: return null
        fun JsonObject.text(key: String) = (this[key] as? JsonPrimitive)?.contentOrNull
        val lat = hit.text("lat")?.toDoubleOrNull()?.takeIf { it in -90.0..90.0 } ?: return null
        val lng = hit.text("lon")?.toDoubleOrNull()?.takeIf { it in -180.0..180.0 } ?: return null
        val country = (hit["address"] as? JsonObject)?.text("country_code").orEmpty().trim().lowercase()
        StayPlace(name, lat, lng, country, now)
    }.getOrNull()

    // The label of her pin on Home's map.
    fun pinLabel(place: StayPlace): String = "Where you are staying: ${place.name}"
}
