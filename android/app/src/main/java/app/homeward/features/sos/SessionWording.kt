package app.homeward.features.sos

// PURE LOGIC: the one line on the active SOS screen that says what is happening with her location.
// It only claims an update was sent when the server confirmed one. Tested in IncidentLogicTest.
object SessionWording {
    // The family link's state: whether what contacts see in the browser is up to date.
    fun linkLine(hasLink: Boolean, pendingWrites: Int, refused: Boolean = false): String? = when {
        !hasLink -> null // no link was sent, so there is nothing to say
        refused -> "Live link is not updating: the server refused it. Call your people to tell them where you are."
        pendingWrites > 0 -> "Live link: saved on your phone. It updates when you have data."
        else -> "Live link: up to date."
    }

    fun locationLine(hasFix: Boolean, fixAgeMinutes: Long?, lastUpdateTime: String?, pointsWaiting: Int): String = when {
        !hasFix -> "No GPS fix yet. Your message says so. Step outside or near a window if you can."
        pointsWaiting > 0 -> "$pointsWaiting location ${if (pointsWaiting == 1) "point" else "points"} saved on your phone. They are sent when you have internet."
        lastUpdateTime != null -> "Last location update sent at $lastUpdateTime. The next goes after 200 m or 5 minutes."
        fixAgeMinutes != null && fixAgeMinutes >= 2 -> "Your last GPS fix is $fixAgeMinutes minutes old. Updates go out when you move 200 m, or every 5 minutes."
        else -> "The family page gets a location update when you move 200 m, or every 5 minutes."
    }
}
