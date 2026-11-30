package app.homeward.features.home

import app.homeward.features.safetypack.SafePlace

// PURE LOGIC: small pieces of Home that need no screen. Tested in HomeTextTest.

// What is open over the bottom bar: nothing (or the card for what the map shows), Help, or More.
enum class HomeDrawer {
    None, Help, More;

    // A tab was tapped: the same tab again closes it, another one replaces it. Only one is open at a time.
    fun tap(tab: HomeDrawer): HomeDrawer = if (this == tab) None else tab
}

object HomeText {
    // Under the place's name in "Help near you": "Police · Open 24 hours".
    fun placeLine(place: SafePlace): String {
        val kind = place.kind.trim().replaceFirstChar { it.uppercase() }
        val open = if (place.open24h) "Open 24 hours" else "Open now"
        return if (kind.isEmpty()) open else "$kind · $open"
    }

    // The line under the Ask bar while Beacon doesn't know where she is. null = nothing to say.
    fun locationHint(allowed: Boolean, located: Boolean): String? = when {
        !allowed -> "Turn on location so Beacon knows which city you're in."
        !located -> "Finding where you are…"
        else -> null
    }
}
