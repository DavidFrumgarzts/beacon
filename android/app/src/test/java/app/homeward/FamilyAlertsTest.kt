package app.homeward

import app.homeward.features.sos.AlertWording
import app.homeward.features.sos.sending.AlertAnswer
import app.homeward.features.sos.sending.AlertKind
import app.homeward.features.sos.sending.AlertStatus
import app.homeward.features.sos.sending.FamilyAlert
import app.homeward.features.sos.sending.FamilyAlerts
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.test.UnconfinedTestDispatcher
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

    // Every alert the app sends by itself, when nothing else has been sent yet (no SOS, so no incident).
    private fun auto(kind: AlertKind) = FamilyAlert(kind, "trip-1", null, "Noa", createdAtMillis = clock, place = "Rua A")

    @Test fun anAutomaticAlertNeverChangesWhatTheSosScreensSay() = runTest {
        val alerts = alerts()
        for (kind in AlertKind.entries.filter { it.automatic }) assertEquals(AlertStatus.Sent(2), alerts.send(auto(kind)))
        assertEquals(listOf(AlertKind.Danger, AlertKind.Still, AlertKind.Late), calls)
        assertEquals(AlertStatus.NotSent, alerts.sos.value); assertEquals(AlertStatus.NotSent, alerts.ended.value)
    }

    @Test fun anAutomaticAlertThatCannotGoDoesNotHoldBackAnSos() = runTest {
        val alerts = FamilyAlerts(file, { online }, { tripSaved }, { test }, { calls += it.kind; if (it.kind.automatic) AlertAnswer.TryLater else answer }, { clock })
        assertEquals(AlertStatus.Waiting, alerts.send(auto(AlertKind.Danger)))
        assertEquals(AlertStatus.Sent(2), alerts.send(alert(AlertKind.Sos)))
        assertEquals(AlertStatus.Sent(2), alerts.send(alert(AlertKind.Ended)))
        assertEquals(listOf(AlertKind.Danger, AlertKind.Sos, AlertKind.Ended), calls)
        assertEquals(listOf(AlertKind.Danger), alerts.waiting().map { it.kind })
    }

    // The slow call is still running when she starts an SOS: the SOS doesn't wait for it.
    @Test fun anAutomaticAlertBeingSentDoesNotMakeAnSosWait() = runTest {
        val slow = CompletableDeferred<AlertAnswer>()
        val alerts = FamilyAlerts(file, { online }, { tripSaved }, { test }, { calls += it.kind; if (it.kind.automatic) slow.await() else answer }, { clock })
        val automatic = async(UnconfinedTestDispatcher(testScheduler)) { alerts.send(auto(AlertKind.Still)) }
        assertEquals(listOf(AlertKind.Still), calls)
        assertEquals(AlertStatus.Sent(2), alerts.send(alert(AlertKind.Sos)))
        slow.complete(AlertAnswer.Sent(1))
        assertEquals(AlertStatus.Sent(1), automatic.await())
        assertEquals(AlertStatus.Sent(2), alerts.sos.value); assertTrue(alerts.waiting().isEmpty())
    }

    @Test fun anAlertSavedByAnOlderBeaconIsStillRead() = runTest {
        file.writeText("""[{"kind":"Sos","tripId":"trip-1","incidentId":"i","name":"Noa","message":"Help","lat":1.0,"lng":2.0,"createdAtMillis":1000,"id":"a"}]""")
        assertEquals(AlertKind.Sos, alerts().waitingFor.value)
        alerts().flush()
        assertEquals(listOf(AlertKind.Sos), calls)
    }

    @Test fun rememberWhatReallyHappenedToTheLastAlert() = runTest {
        val lastFile = File.createTempFile("last_alert", ".json").apply { deleteOnExit() }
        fun alerts() = FamilyAlerts(file, { online }, { tripSaved }, { test }, { answer }, { clock }, lastFile)
        suspend fun last(kind: AlertKind, next: AlertAnswer): String { answer = next; alerts().send(alert(kind)); return alerts().last.value!!.let { "${it.what}. ${it.status}" } }
        assertEquals("SOS. Sent to 2", last(AlertKind.Sos, AlertAnswer.Sent(2)))
        assertEquals("I'm OK. Nobody has alerts on yet", last(AlertKind.Ok, AlertAnswer.Sent(0)))
        assertEquals("SOS is over. Not sent: too many alerts today", last(AlertKind.Ended, AlertAnswer.TooMany))
        assertEquals("Hasn't moved for 5 minutes. Not sent", last(AlertKind.Still, AlertAnswer.Refused))
        online = false
        alerts().send(alert(AlertKind.Ok)) // not sent and not kept: nothing to remember
        alerts().send(alert(AlertKind.Sos))
        assertEquals(AlertKind.Sos, alerts().waitingFor.value)
        online = true; clock += 25 * 60 * 60_000L; alerts().flush()
        assertEquals("Not sent: no connection for a day", alerts().last.value!!.status)
        assertNull(alerts().waitingFor.value)
    }

    @Test fun onlyASentAlertGetsTheGreenTick() {
        assertTrue(AlertWording.summarize(AlertStatus.Sent(1)).anyDelivered)
        assertEquals("Alert sent to 2 phones", AlertWording.summarize(AlertStatus.Sent(2)).headline)
        for (s in listOf(AlertStatus.NotSent, AlertStatus.Sending, AlertStatus.Waiting, AlertStatus.Nobody, AlertStatus.TestMode)) assertFalse(AlertWording.summarize(s).anyDelivered)
        assertTrue(AlertWording.ended(AlertStatus.Nobody).contains("didn't reach anyone"))
    }
}
