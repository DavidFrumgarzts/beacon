package app.homeward.features.ask

// PURE LOGIC: what Ask Beacon may talk about. The rules themselves are in AskBeaconPrompt.TEMPLATE (the same words as
// web/js/scope.js and the server). If the model calls a question off-topic although the words sound like trouble
// (isUrgent, no AI), its refusal is never shown. Tested in AskScopeTest.
object AskScope {
    const val OFF_TOPIC = "I can only help with safety, getting help and finding your way."
    const val URGENT_PATTERN = """\b(help|sos|emergenc\w*|police|ambulance|hospital|doctor|danger\w*|unsafe|scared|afraid|terrified|panic\w*|follow(ed|ing|s)?|stalk\w*|threat\w*|attack\w*|assault\w*|rap(e|ed|ist)|grop\w*|harass\w*|abus\w*|kidnap\w*|trapped|locked in|robb\w*|mugg\w*|stole\w*|knife|gun|shot|shooting|stabb\w*|hurt\w*|injur\w*|bleed\w*|blood|pain|sick|faint\w*|dizzy|unconscious|breath\w*|chok\w*|allerg\w*|poison\w*|drugged|spiked|overdos\w*|suicid\w*|kill\w*|die|dying|self.harm|fire|crash\w*|accident|drown\w*|scam\w*|cheat\w*|overcharg\w*|taxi|driver|atm|lost|missing)\b"""
    private val urgent = Regex(URGENT_PATTERN, RegexOption.IGNORE_CASE)

    fun isOffTopic(answer: String) = answer.contains("can only help with safety", ignoreCase = true)
    fun isUrgent(question: String) = urgent.containsMatchIn(question)
}
