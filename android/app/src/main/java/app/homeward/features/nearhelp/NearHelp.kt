package app.homeward.features.nearhelp

import app.homeward.device.GeoPoint
import app.homeward.features.offlinemap.OfflineArea
import app.homeward.features.safetypack.SafePlace
import app.homeward.features.safetypack.SafetyPack
import java.util.Locale

// PURE LOGIC: keeps "Help near you" honest when she is far from the city of the saved pack (a pack for Rio,
// the phone in Chicago). Then nothing from that pack is "near her": Beacon shows real places around where she is
// (OpenStreetMap, NearbyPlacesStore) or says plainly that none is saved, and gives the emergency number of the
// country she is in when the phone knows it without the network. No AI. Tested in NearHelpTest.
object NearHelp {
    const val FAR_M = 100_000.0 // further than this from everything in the pack = another city
    const val NONE = "No saved places near you yet."
    private const val AROUND_DEG = 0.02 // the box searched around her: about 2 km each way

    // Is everything the pack knows (its places, its areas) more than 100 km from her?
    fun farFromPack(here: GeoPoint, pack: SafetyPack): Boolean {
        val points = pack.safePlaces.map { GeoPoint(it.lat, it.lng) } + pack.zones.flatMap { z -> z.polygon.map { GeoPoint(it[0], it[1]) } }
        return points.none { here.metersTo(it) <= FAR_M }
    }

    // The box around her that is searched for police, hospitals and pharmacies.
    fun box(here: GeoPoint): OfflineArea.Box = OfflineArea.Box(here.lat + AROUND_DEG, here.lng + AROUND_DEG, here.lat - AROUND_DEG, here.lng - AROUND_DEG)

    // A number to call, and the words on its button: "Police 911", or "Police 190 (Brazil)" when all Beacon has
    // is the saved pack's number for another country.
    data class Call(val number: String, val label: String)

    fun police(far: Boolean, pack: SafetyPack, countryCode: String?): Call = call("Police", far, pack.police, pack.country, EmergencyNumbers.forCountry(countryCode)?.police)
    fun ambulance(far: Boolean, pack: SafetyPack, countryCode: String?): Call = call("Ambulance", far, pack.ambulance, pack.country, EmergencyNumbers.forCountry(countryCode)?.ambulance)

    private fun call(what: String, far: Boolean, saved: String, savedCountry: String, here: String?): Call = when {
        !far -> Call(saved, "$what $saved")
        here != null -> Call(here, "$what $here")
        else -> Call(saved, if (savedCountry.isBlank()) "$what $saved" else "$what $saved ($savedCountry)")
    }

    // The pack as it holds where she is: unchanged near its city. Far from it, its places and areas are not near
    // her, so they are left out; the places found around her take their place, and the numbers are her country's
    // when known. Everything else (its city's name, phrases, scams) stays as saved.
    fun packFor(here: GeoPoint?, pack: SafetyPack, nearby: List<SafePlace>, countryCode: String?): SafetyPack {
        if (here == null || !farFromPack(here, pack)) return pack
        val numbers = EmergencyNumbers.forCountry(countryCode)
        return pack.copy(safePlaces = nearby, zones = emptyList(), police = numbers?.police ?: pack.police, ambulance = numbers?.ambulance ?: pack.ambulance)
    }

    // The pack an SOS uses: its call button, its texts, the place and phrase it shows, and what family sees.
    // Stricter than packFor: an SOS must never use another country's number or phrases.
    //  - A fresh fix decides whether she is in the pack's city. With an old fix or none (she has just landed),
    //    the country of the phone's mobile network can say she has left it.
    //  - Away from the pack: that country's numbers; the pack's only when it is the same country; else 112.
    //  - Phrases stay only in the pack's country. Anywhere else they are shown in English (as on the iPhone).
    // `saved` is false when the pack is only the built-in Rio demo, so it says nothing about where she is.
    fun packForSos(here: GeoPoint?, fresh: Boolean, pack: SafetyPack, saved: Boolean, nearby: List<SafePlace>, countryCode: String?): SafetyPack {
        val phone = countryCode.orEmpty().trim().lowercase()
        val sameCountry = phone.isNotEmpty() && phone == codeOf(pack.country)
        val leftCountry = !sameCountry && (phone.isNotEmpty() || !saved)
        val far = here != null && farFromPack(here, pack)
        val away = if (here != null && (fresh || !leftCountry)) far else leftCountry
        if (!away) return pack

        val numbers = EmergencyNumbers.forCountry(phone)
        val country = if (sameCountry) pack.country else if (phone in codes.values) Locale("", phone).getDisplayCountry(Locale.ENGLISH) else "an unknown country"
        val moved = pack.copy(
            // Her city isn't known here. The family page writes "the police in (city)", so it gets the country.
            city = country, country = country, zones = emptyList(), safePlaces = if (far) nearby else emptyList(), // an old fix by the pack's city isn't where she is
            police = numbers?.police ?: if (sameCountry) pack.police else EmergencyNumbers.UNKNOWN,
            ambulance = numbers?.ambulance ?: if (sameCountry) pack.ambulance else EmergencyNumbers.UNKNOWN,
        )
        if (sameCountry) return moved
        return moved.copy(
            embassyName = "", embassyPhone = "", localPhrases = pack.localPhrases.map { it.copy(local = it.english) },
        )
    }

    // "Brazil" -> "br", from Java's own list of countries; "" when the name isn't in it.
    private fun codeOf(country: String): String = codes[country.trim().lowercase()].orEmpty()
    private val codes: Map<String, String> by lazy {
        Locale.getISOCountries().associate { Locale("", it).getDisplayCountry(Locale.ENGLISH).lowercase() to it.lowercase() }
    }
}
