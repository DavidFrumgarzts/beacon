package app.homeward.features.onboarding

// PURE LOGIC: "her people", one question per screen, in the website's words (web/live/js/onboard.js, people()):
// her first name -> who should hear from her -> their number -> the list of who is added.
// Tested in PeopleAskTest.
enum class PeopleQuestion { Me, Who, Phone, List }

object PeopleAsk {
    // Where the step opens: her name if Beacon doesn't have it, the list if someone is added, else "who".
    fun first(name: String, contacts: Int): PeopleQuestion = when {
        name.isBlank() -> PeopleQuestion.Me
        contacts > 0 -> PeopleQuestion.List
        else -> PeopleQuestion.Who
    }

    // After her name: straight to the list when she already has people.
    fun afterMe(contacts: Int): PeopleQuestion = if (contacts > 0) PeopleQuestion.List else PeopleQuestion.Who

    // "Back" under a question; null = the screen has none (back leaves the step).
    fun back(q: PeopleQuestion): PeopleQuestion? = when (q) {
        PeopleQuestion.Who -> PeopleQuestion.Me
        PeopleQuestion.Phone -> PeopleQuestion.Who
        else -> null
    }

    fun headline(q: PeopleQuestion, their: String = ""): String = when (q) {
        PeopleQuestion.Me -> "First, what's\nyour name?"
        PeopleQuestion.Who -> "Who should\nhear from you?"
        PeopleQuestion.Phone -> "What's ${their.trim()}'s\nnumber?"
        PeopleQuestion.List -> "Your people"
    }

    fun hint(q: PeopleQuestion): String = when (q) {
        PeopleQuestion.Me -> "Your first name"
        PeopleQuestion.Who -> "Their name, e.g. Mom"
        PeopleQuestion.Phone -> "Phone with country code, e.g. +972…"
        PeopleQuestion.List -> ""
    }

    fun button(q: PeopleQuestion, their: String = ""): String = when (q) {
        PeopleQuestion.Phone -> "Add ${their.trim()}"
        PeopleQuestion.List -> "Continue"
        else -> "Next"
    }

    // The one line under the field when "Next" was pressed on something that can't be used.
    fun error(q: PeopleQuestion): String = when (q) {
        PeopleQuestion.Me -> "Type your first name."
        PeopleQuestion.Who -> "Type their name, like Mom."
        PeopleQuestion.Phone -> "Type the number with + and the country code, like +1 212 555 0100."
        PeopleQuestion.List -> ""
    }

    const val PICK = "Choose from contacts"
    const val MORE = "Add another person"
    const val FAMILY_DESCRIPTION = "The traveler in a hug with her mother and father, a dog beside them."
}
