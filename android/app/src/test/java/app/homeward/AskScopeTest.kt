package app.homeward

import app.homeward.features.ask.AskBeaconPrompt
import app.homeward.features.ask.AskScope
import org.junit.Assert.*
import org.junit.Test
import java.io.File

// Ask Beacon's subjects: the same words as the website, and trouble is never left with a refusal.
class AskScopeTest {
    @Test fun sameWordsAsTheWebsiteAndInThePrompt() {
        val web = File("../../web/js/scope.js").readText()
        assertTrue(web.contains("\"${AskScope.OFF_TOPIC}\"")); assertTrue(web.contains(AskScope.URGENT_PATTERN))
        assertTrue(AskBeaconPrompt.TEMPLATE.contains(AskScope.OFF_TOPIC)); assertTrue(AskScope.isOffTopic(AskScope.OFF_TOPIC))
    }

    @Test fun troubleIsUrgentAndOffTopicIsNot() {
        listOf("Someone is following me", "I was raped", "i want to kill myself", "I can't breathe", "My drink was spiked", "he has a KNIFE", "I'm lost").forEach { assertTrue(it, AskScope.isUrgent(it)) }
        listOf("Tell me a joke", "Write Python code for me", "Who won the game?", "Give me a pasta recipe").forEach { assertFalse(it, AskScope.isUrgent(it)) }
    }
}
