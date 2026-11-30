package app.homeward.features.ask

// PURE LOGIC, no AI: is what she typed into Ask Beacon a place she wants to walk to?
// Same rules as the website (web/js/trip.js destinationFrom, web/live/js/app.js mightBePlace). Tested in DestinationTest.
object Destination {
    private val I = RegexOption.IGNORE_CASE
    private val ENDING = Regex("""[?.!]+$""")
    private val ASKED = Regex("""^(?:(?:show|give) me )?(?:the )?(?:directions?|route|way|walk|take me|navigate|walk me|get me|bring me|go|how (?:(?:do|can|would|should) (?:i|we) |to )(?:get|walk|go)|(?:i|we) (?:want|need|have|would like|'d like) to (?:get|walk|go)|(?:i'm|i am|we're|we are) (?:going|walking|heading))\s+to\s+(?:the\s+)?(.{2,80})$""", I)
    private val HER_OWN_PLACE = Regex("""^(my |the )?(hotel|start|home)$|^where i started$""", I)
    private val WHERE = Regex("""^(?:where is|where's|find|search for|show me|show)\s+(?:the\s+)?(.{2,80})$""", I)
    private val NOT_A_PLACE = Regex("""\b(help|police|hospital|pharmacy|embassy|consulate|areas?|i|my|me|safe)\b""", I)
    private val STREET = Regex("""\b(street|st|avenue|ave|road|rd|drive|dr|boulevard|blvd|lane|ln|way|place|pl|court|ct|square|sq|parkway|pkwy|highway|hwy|rua|rue|calle|via|strasse|straße|avenida|av)\b""", I)
    private val STARTS_WITH_NUMBER = Regex("""^\d+[a-z]?\s+\S+""", I)
    private val ENDS_WITH_NUMBER = Regex("""\s\d+[a-z]?$""", I)
    private val A_QUESTION = Regex("""\b(is|are|what|why|who|when|safe|legit)\b""", I)
    private val SAFETY_WORDS = Regex("""\b(help|police|follow\w*|scared|danger|unsafe|safe|hurt|hospital|doctor|sick|bleed|pharmac\w*|medicine|emergency|number|call|scam|legit|area|avoid|hotel|back|hi|hello|hey|thanks?|ok|yes|no)\b""", I)
    private val SPACES = Regex("""\s+""")

    // "233 S Wacker Dr", "directions to Millennium Park", "how do I get to the Art Institute?", "where is Navy Pier":
    // the place to find on the map. Null for help and safety questions and for the way to her own hotel.
    fun from(text: String): String? {
        val t = bare(text)
        ASKED.find(t)?.let { return if (HER_OWN_PLACE.containsMatchIn(it.groupValues[1])) null else it.groupValues[1].trim() }
        WHERE.find(t)?.let { if (!NOT_A_PLACE.containsMatchIn(it.groupValues[1])) return it.groupValues[1].trim() }
        val address = t.split(SPACES).size <= 10 && (STARTS_WITH_NUMBER.containsMatchIn(t) || ENDS_WITH_NUMBER.containsMatchIn(t)) &&
            STREET.containsMatchIn(t) && !A_QUESTION.containsMatchIn(t)
        return if (address) t else null
    }

    // What she typed without the "?" or "." at the end: the words to search the map for.
    fun bare(text: String): String = text.trim().replace(ENDING, "")

    // A few words that aren't a question and aren't about safety ("Navy Pier", "Art Institute"): they only might be a
    // place, so Beacon tries them as one nearby and says nothing when they aren't.
    fun mightBePlace(text: String): Boolean {
        val t = text.trim()
        return bare(t).split(SPACES).size <= 6 && !t.endsWith("?") && !SAFETY_WORDS.containsMatchIn(t)
    }
}
