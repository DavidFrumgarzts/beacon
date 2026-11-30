package app.homeward

import app.homeward.features.sos.AlertWording
import app.homeward.features.sos.sending.AlertAnswer
import app.homeward.features.sos.sending.AlertKind
import app.homeward.features.sos.sending.AlertStatus
import app.homeward.features.sos.sending.FamilyAlert
import app.homeward.features.sos.sending.FamilyAlerts
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.runTest
import org.junit.Assert.*
import org.junit.Test
import java.io.File

// An SOS with no internet is kept and goes out later, in order; "I'm OK" never waits; "sent" is only said when a
// phone was really sent the alert.
@OptIn(ExperimentalCoroutinesApi::class)
class FamilyAlertsTest {
    private val file = File.createTempFile("family_alerts", ".json").apply { deleteOnExit() }
    private var online = true; private var tripSaved = true; private var test = false; private var clock = 1_000L
    private var answer: AlertAnswer = AlertAnswer.Sent(2)
    private val calls = mutableListOf<AlertKind>()
    private fun alerts() = FamilyAlerts(file, { online }, { tripSaved }, { test }, { calls += it.kind; answer }, { clock })
    private fun alert(kind: AlertKind) = FamilyAlert(kind, "trip-1", if (kind == AlertKind.Ok) null else "incident-1", "Noa", "Help", createdAtMillis = clock)

    @Test fun sosGoesAtOnceWhenOnline() = runTest {
        val alerts = alerts()
        assertEquals(AlertStatus.Sent(2), alerts.send(alert(AlertKind.Sos)))
        assertEquals(AlertStatus.Sent(2), alerts.sos.value); assertTrue(alerts.waiting().isEmpty())
    }

    @Test fun offlineSosSurvivesARestartAndGoesBeforeItsOver() = runTest {
        online = false
        val alerts = alerts()
        assertEquals(AlertStatus.Waiting, alerts.send(alert(AlertKind.Sos)))
        assertEquals(AlertStatus.Waiting, alerts.send(alert(AlertKind.Ended)))
        assertTrue(calls.isEmpty())
        online = true
        alerts().flush() // a new one, as after the app was closed
        assertEquals(listOf(AlertKind.Sos, AlertKind.Ended), calls); assertTrue(alerts.waiting().isEmpty())
    }

    @Test fun waitsUntilTheServerHasTheTrip() = runTest {
        tripSaved = false
        val alerts = alerts()
        assertEquals(AlertStatus.Waiting, alerts.send(alert(AlertKind.Sos))); assertTrue(calls.isEmpty())
        tripSaved = true; alerts.flush()
        assertEquals(AlertStatus.Sent(2), alerts.sos.value)
    }

    @Test fun aFailedTryKeepsTheSosAndHoldsBackTheRest() = runTest {
        answer = AlertAnswer.TryLater
        val alerts = alerts()
        alerts.send(alert(AlertKind.Sos)); alerts.send(alert(AlertKind.Ended))
        assertEquals(listOf(AlertKind.Sos, AlertKind.Sos), calls) // "it's over" never goes before the SOS
        assertEquals(AlertStatus.Waiting, alerts.sos.value); assertEquals(2, alerts.waiting().size)
    }

    @Test fun noPhonesOrRefusedOrADayOldIsNotCalledSent() = runTest {
        answer = AlertAnswer.Sent(0); assertEquals(AlertStatus.Nobody, alerts().send(alert(AlertKind.Sos)))
        answer = AlertAnswer.Refused; assertEquals(AlertStatus.Nobody, alerts().send(alert(AlertKind.Sos)))
        online = false
        val alerts = alerts(); alerts.send(alert(AlertKind.Sos)); calls.clear()
        online = true; clock += 25 * 60 * 60_000L; alerts.flush()
        assertTrue(calls.isEmpty()); assertTrue(alerts.waiting().isEmpty()); assertEquals(AlertStatus.Nobody, alerts.sos.value)
    }

    @Test fun imOkNeverWaits() = runTest {
        online = false
        assertEquals(AlertStatus.Offline, alerts().send(alert(AlertKind.Ok)))
        online = true; answer = AlertAnswer.TryLater
        assertEquals(AlertStatus.Offline, alerts().send(alert(AlertKind.Ok)))
        assertTrue(alerts().waiting().isEmpty())
        answer = AlertAnswer.Sent(1)
        assertEquals("\"I'm OK\" was sent to 1 phone.", AlertWording.imOk(alerts().send(alert(AlertKind.Ok))))
    }

    @Test fun testModeSendsNothing() = runTest {
        test = true
        val alerts = alerts()
        for (kind in AlertKind.entries) assertEquals(AlertStatus.TestMode, alerts.send(alert(kind)))
        assertTrue(calls.isEmpty()); assertTrue(alerts.waiting().isEmpty())
    }

    @Test fun onlyASentAlertGetsTheGreenTick() {
        assertTrue(AlertWording.summarize(AlertStatus.Sent(1)).anyDelivered)
        assertEquals("Alert sent to 2 phones", AlertWording.summarize(AlertStatus.Sent(2)).headline)
        for (s in listOf(AlertStatus.NotSent, AlertStatus.Sending, AlertStatus.Waiting, AlertStatus.Nobody, AlertStatus.TestMode)) assertFalse(AlertWording.summarize(s).anyDelivered)
        assertTrue(AlertWording.ended(AlertStatus.Nobody).contains("didn't reach anyone"))
    }
}
