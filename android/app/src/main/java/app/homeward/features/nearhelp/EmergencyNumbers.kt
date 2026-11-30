package app.homeward.features.nearhelp

// PURE LOGIC: the emergency numbers for a country, from its two-letter code. The same table as the website
// (web/js/emergency.js). A country that isn't listed gives null: Beacon then shows the saved pack's number and
// says which country it is for, rather than guess. Tested in NearHelpTest.
object EmergencyNumbers {
    data class Numbers(val police: String, val ambulance: String)

    // The SOS's number when the country isn't known: mobile phones treat 112 as an emergency number (as on iPhone and web).
    const val UNKNOWN = "112"

    private fun same(n: String) = Numbers(n, n)
    private val eu112 = listOf("at", "be", "bg", "hr", "cy", "cz", "dk", "ee", "fi", "fr", "de", "gr", "hu", "ie", "it", "lv", "lt", "lu", "mt", "nl",
        "pl", "pt", "ro", "sk", "si", "es", "se", "is", "no", "ch", "li", "ru", "ua", "tr")
    private val numbers: Map<String, Numbers> = mapOf(
        "us" to same("911"), "ca" to same("911"), "mx" to same("911"), "ar" to same("911"), "ph" to same("911"),
        "gb" to same("999"), "au" to same("000"), "nz" to same("111"),
        "br" to Numbers("190", "192"), "jp" to Numbers("110", "119"), "cn" to Numbers("110", "120"),
        "il" to Numbers("100", "101"), "eg" to Numbers("122", "123"), "th" to Numbers("191", "1669"),
        "za" to Numbers("10111", "10177"), "co" to same("123"), "pe" to Numbers("105", "106"), "cl" to Numbers("133", "131"),
        "id" to Numbers("110", "118"), "vn" to Numbers("113", "115"), "ae" to Numbers("999", "998"),
        "sg" to Numbers("999", "995"), "kr" to Numbers("112", "119"), "ma" to Numbers("19", "15"), "in" to Numbers("112", "108"),
    ) + eu112.associateWith { same("112") }

    fun forCountry(code: String?): Numbers? = numbers[code.orEmpty().trim().lowercase()]
}
