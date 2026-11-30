package app.homeward

import app.homeward.features.ask.Destination
import org.junit.Assert.*
import org.junit.Test

// Checks which texts typed into Ask Beacon count as a place to walk to (same cases as web/tests/destination.test.js),
// and which short texts are tried quietly as a place nearby.
class DestinationTest {
    @Test fun takesAStreetAddress() {
        assertEquals("233 S Wacker Dr", Destination.from("233 S Wacker Dr"))
        assertEquals("Rua Augusta 120", Destination.from("Rua Augusta 120"))
    }

    @Test fun takesDirectionsToAndTakeMeTo() {
        assertEquals("Millennium Park", Destination.from("Directions to Millennium Park"))
        assertEquals("Art Institute", Destination.from("how do I get to the Art Institute?"))
        assertEquals("Union Station", Destination.from("take me to Union Station"))
    }

    @Test fun leavesQuestionsAndTheWayBackAlone() {
        for (q in listOf("Where can I get help?", "Is 5th street safe", "way to my hotel", "I think I'm being followed")) assertNull(q, Destination.from(q))
    }

    @Test fun understandsEverydayWording() {
        assertEquals("Navy Pier", Destination.from("how to get to Navy Pier"))
        assertEquals("Willis Tower", Destination.from("I want to go to Willis Tower"))
        assertEquals("Art Institute", Destination.from("where is the Art Institute?"))
        assertEquals("Union Station", Destination.from("walk me to Union Station"))
    }

    @Test fun stillLeavesHelpQuestionsAlone() {
        assertNull(Destination.from("where is the nearest hospital"))
        assertNull(Destination.from("show me the areas to avoid"))
    }

    @Test fun aFewPlainWordsMightBeAPlace() {
        for (t in listOf("Navy Pier", "Art Institute.", "Museu de Arte do Rio")) assertTrue(t, Destination.mightBePlace(t))
        assertEquals("Art Institute", Destination.bare(" Art Institute. "))
    }

    @Test fun questionsSafetyWordsAndLongTextsAreNotTriedAsAPlace() {
        for (t in listOf("Navy Pier?", "Is this area OK now?", "Where can I get help?", "I think I'm being followed", "I am scared", "police", "my hotel", "thanks", "ok",
            "pharmacies", "What should I do when a stranger keeps talking to me")) assertFalse(t, Destination.mightBePlace(t))
    }
}
