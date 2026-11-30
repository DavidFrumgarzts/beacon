package app.homeward.features.contacts

// PURE LOGIC: the words about her link: the one line on the People screen and in setup, and the message that carries
// it. This app shares where she is only in alerts, so it never says "at any time" as the iPhone (which shares all the
// time) does. Tested in FamilyLinkTextTest.
object FamilyLinkText {
    const val SHARE = "Share your link"
    const val COPY = "Copy the link"
    const val COPIED = "Copied. Paste it in a message to them."
    const val NO_LINK = "Beacon needs a connection once to make the link."
    const val NOBODY = "Add someone first."
    const val PAUSED = "Automatic alerts are paused. SOS is not."

    // `inImOk` = she chose to add where she is to "I'm OK" (More on Home).
    fun line(paused: Boolean, inImOk: Boolean): String {
        if (paused) return PAUSED
        val ok = if (inImOk) ", in \"I'm OK\"" else ""
        return "Anyone with your link can see where you are during an SOS$ok and in automatic alerts, which work while Beacon is open."
    }

    fun message(name: String, link: String): String {
        val who = name.trim()
        return "${who.ifEmpty { "I" }} added you to Beacon. Open this link and tap \"Get alerts on this phone\" to get ${if (who.isEmpty()) "my" else "$who's"} SOS: $link"
    }
}
