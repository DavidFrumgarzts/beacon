package app.homeward

import app.homeward.features.contacts.FamilyLinkText
import org.junit.Assert.*
import org.junit.Test

// The line about her link is true for this app: it shares where she is only in alerts.
class FamilyLinkTextTest {
    @Test fun saysWhatIsReallyShared() {
        assertEquals("Anyone with your link can see where you are during an SOS and in automatic alerts, which work while Beacon is open.", FamilyLinkText.line(paused = false, inImOk = false))
        assertEquals("Anyone with your link can see where you are during an SOS, in \"I'm OK\" and in automatic alerts, which work while Beacon is open.", FamilyLinkText.line(paused = false, inImOk = true))
        assertFalse(FamilyLinkText.line(false, true).contains("any time"))
        assertEquals("Automatic alerts are paused. SOS is not.", FamilyLinkText.line(paused = true, inImOk = true))
    }

    @Test fun theMessageAsksThemToTurnOnAlerts() {
        assertEquals("Noa added you to Beacon. Open this link and tap \"Get alerts on this phone\" to get Noa's SOS: https://x/f/1", FamilyLinkText.message(" Noa ", "https://x/f/1"))
        assertEquals("I added you to Beacon. Open this link and tap \"Get alerts on this phone\" to get my SOS: https://x/f/1", FamilyLinkText.message("", "https://x/f/1"))
    }
}
