package app.homeward

import app.homeward.features.onboarding.PeopleAsk
import app.homeward.features.onboarding.PeopleQuestion
import org.junit.Assert.*
import org.junit.Test

// Checks "her people", one question per screen: where it opens, the order, and the website's words.
class PeopleAskTest {
    @Test fun opensOnWhatIsMissing() {
        assertEquals(PeopleQuestion.Me, PeopleAsk.first(name = "", contacts = 0))
        assertEquals(PeopleQuestion.Me, PeopleAsk.first(name = "  ", contacts = 2))
        assertEquals(PeopleQuestion.Who, PeopleAsk.first(name = "Noa", contacts = 0))
        assertEquals(PeopleQuestion.List, PeopleAsk.first(name = "Noa", contacts = 1))
    }

    @Test fun afterHerNameComesWhoOrTheList() {
        assertEquals(PeopleQuestion.Who, PeopleAsk.afterMe(contacts = 0))
        assertEquals(PeopleQuestion.List, PeopleAsk.afterMe(contacts = 1))
    }

    @Test fun backGoesOneQuestionBack() {
        assertNull(PeopleAsk.back(PeopleQuestion.Me))
        assertEquals(PeopleQuestion.Me, PeopleAsk.back(PeopleQuestion.Who))
        assertEquals(PeopleQuestion.Who, PeopleAsk.back(PeopleQuestion.Phone))
        assertNull(PeopleAsk.back(PeopleQuestion.List))
    }

    @Test fun headlinesAreTheWebsites() {
        assertEquals("First, what's\nyour name?", PeopleAsk.headline(PeopleQuestion.Me))
        assertEquals("Who should\nhear from you?", PeopleAsk.headline(PeopleQuestion.Who))
        assertEquals("What's Mom's\nnumber?", PeopleAsk.headline(PeopleQuestion.Phone, " Mom "))
        assertEquals("Your people", PeopleAsk.headline(PeopleQuestion.List))
    }

    @Test fun hintsAndButtons() {
        assertEquals("Your first name", PeopleAsk.hint(PeopleQuestion.Me))
        assertEquals("Their name, e.g. Mom", PeopleAsk.hint(PeopleQuestion.Who))
        assertEquals("Phone with country code, e.g. +972…", PeopleAsk.hint(PeopleQuestion.Phone))
        assertEquals("Next", PeopleAsk.button(PeopleQuestion.Me))
        assertEquals("Next", PeopleAsk.button(PeopleQuestion.Who))
        assertEquals("Add Mom", PeopleAsk.button(PeopleQuestion.Phone, "Mom"))
        assertEquals("Continue", PeopleAsk.button(PeopleQuestion.List))
    }

    @Test fun everyQuestionSaysWhatIsWrong() {
        assertEquals("Type your first name.", PeopleAsk.error(PeopleQuestion.Me))
        assertEquals("Type their name, like Mom.", PeopleAsk.error(PeopleQuestion.Who))
        assertEquals("Type the number with + and the country code, like +1 212 555 0100.", PeopleAsk.error(PeopleQuestion.Phone))
    }
}
