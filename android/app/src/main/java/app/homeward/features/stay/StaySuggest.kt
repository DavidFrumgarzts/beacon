package app.homeward.features.stay

import app.homeward.device.GeoPoint
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import java.net.URLEncoder
import java.util.Locale

// PURE LOGIC, no AI: the addresses suggested while she types where she's staying. They come from Photon
// (photon.komoot.io, OpenStreetMap data, made for this): OpenStreetMap's own search (Nominatim) must not be asked
// while somebody types, so it is asked only when she taps Save. Tested in StaySuggestTest.
object StaySuggest {
    const val MIN_LETTERS = 3
    const val PAUSE_MILLIS = 400L // asked once she stops typing for this long
    const val MAX = 4

    // The question. `near` puts closer places first, rounded to about a kilometre. Farther ones stay: her hotel
    // can be in another city.
    fun url(typed: String, near: GeoPoint?): String {
        val at = near?.let { String.format(Locale.US, "&lat=%.2f&lon=%.2f", it.lat, it.lng) }.orEmpty()
        return "https://photon.komoot.io/api/?q=${URLEncoder.encode(typed, "UTF-8")}$at&limit=8&lang=en"
    }

    // The answer as places ready to save, each named by its full address. Empty when there are none or it can't be
    // read. One with no name or no usable point is left out.
    fun parse(json: String, now: Long): List<StayPlace> = runCatching {
        Json.parseToJsonElement(json).jsonObject["features"]!!.jsonArray.mapNotNull { place(it as? JsonObject ?: return@mapNotNull null, now) }
            .distinctBy { it.name }.take(MAX)
    }.getOrDefault(emptyList())

    private fun place(feature: JsonObject, now: Long): StayPlace? = runCatching {
        val about = feature["properties"]!!.jsonObject
        fun text(key: String) = (about[key] as? JsonPrimitive)?.contentOrNull?.trim()?.takeIf { it.isNotEmpty() }
        if (text("type").let { it != null && it != "house" && it != "street" }) return null // a whole town is not an address
        val point = feature["geometry"]!!.jsonObject["coordinates"]!!.jsonArray.map { (it as JsonPrimitive).doubleOrNull!! } // [lng, lat]
        val street = text("street")?.let { s -> text("housenumber")?.let { "$s $it" } ?: s }
        val name = listOfNotNull(text("name"), street, text("city"), text("country")).distinct().joinToString(", ")
        if (text("name") == null && street == null || point[1] !in -90.0..90.0 || point[0] !in -180.0..180.0) null
        else StayPlace(StayPlaces.typed(name), point[1], point[0], text("countrycode").orEmpty().lowercase(), now)
    }.getOrNull()
}
