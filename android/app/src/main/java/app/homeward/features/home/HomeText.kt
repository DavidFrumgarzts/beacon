package app.homeward.features.home

import app.homeward.features.safetypack.SafePlace
import app.homeward.features.safetypack.SafetyZone
import app.homeward.features.safetypack.ZoneLevel

// PURE LOGIC: small pieces of Home that need no screen. Tested in HomeTextTest.

// What is open over the bottom bar: nothing (or the card for what the map shows), Help, or More.
enum class HomeDrawer {
    None, Help, More;

    // A tab was tapped: the same tab again closes it, another one replaces it. Only one is open at a time.
    fun tap(tab: HomeDrawer): HomeDrawer = if (this == tab) None else tab
}

object HomeText {
    const val ADD_STAY = "Add where you're staying"
    const val NO_FIX = "Beacon doesn't know where you are yet. Allow location and try again."
    const val ALREADY_THERE = "You're already there."

    // Under the place's name in "Help near you": "Police · open 24 hours".
    fun placeLine(place: SafePlace): String {
        val kind = place.kind.trim().replaceFirstChar { it.uppercase() }
        val open = if (place.open24h) "open 24 hours" else "open now"
        return if (kind.isEmpty()) open.replaceFirstChar { it.uppercase() } else "$kind · $open"
    }

    // The map key under the Ask bar: only what is drawn on the map now.
    fun legend(zones: List<SafetyZone>): List<ZoneLevel> = listOf(ZoneLevel.Avoid, ZoneLevel.Careful).filter { level -> zones.any { it.level == level } }

    // The line under the Ask bar while Beacon doesn't know where she is. null = nothing to say.
    fun locationHint(allowed: Boolean, located: Boolean): String? = when {
        !allowed -> "Turn on location so Beacon knows which city you're in."
        !located -> "Finding where you are…"
        else -> null
    }
}
