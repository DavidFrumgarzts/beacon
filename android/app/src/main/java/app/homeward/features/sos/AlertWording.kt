package app.homeward.features.sos

import app.homeward.features.sos.sending.AlertStatus

// PURE LOGIC: the honest words about a push alert (the same as the website and the iPhone). It says "sent" only
// when at least one phone was sent the alert, and never that anyone has seen it. Tested in FamilyAlertsTest.
object AlertWording {
    private fun phones(n: Int) = if (n == 1) "1 phone" else "$n phones"

    // anyDelivered (the green tick) = at least one phone was sent the alert.
    fun summarize(status: AlertStatus): DeliveryWording.Summary = when (status) {
        is AlertStatus.Sent -> DeliveryWording.Summary("Alert sent to ${phones(status.phones)}", listOf("Beacon can't tell if it was seen."), true)
        AlertStatus.NotSent, AlertStatus.Sending -> DeliveryWording.Summary("Sending your SOS", emptyList(), false)
        AlertStatus.Waiting, AlertStatus.Offline -> DeliveryWording.Summary("Not sent yet", listOf("It needs internet. Keep Beacon open: it sends by itself when you're back online. If you have phone signal, call now."), false)
        AlertStatus.Nobody -> DeliveryWording.Summary("Your SOS didn't reach anyone", listOf("Your people may not have turned on Beacon alerts. Call them, or the number below."), false)
        AlertStatus.TestMode -> DeliveryWording.Summary("Test mode: nothing was sent", emptyList(), false)
    }

    fun ended(status: AlertStatus): String = when (status) {
        is AlertStatus.Sent -> "Alert sent: your SOS is over."
        AlertStatus.Sending -> "Telling your people it's over…"
        AlertStatus.Waiting, AlertStatus.Offline -> "The alert that it's over sends when you're back online. Call your people to tell them."
        AlertStatus.TestMode -> "Test mode: the alert that it's over was not sent."
        AlertStatus.NotSent, AlertStatus.Nobody -> "The alert that it's over didn't reach anyone. Call your people to tell them."
    }

    fun imOk(status: AlertStatus): String = when (status) {
        is AlertStatus.Sent -> "\"I'm OK\" was sent to ${phones(status.phones)}."
        AlertStatus.Nobody -> "Not sent. None of your people has turned on Beacon alerts yet."
        AlertStatus.TestMode -> "Test mode: \"I'm OK\" was not sent."
        else -> "Not sent. Beacon needs internet to send \"I'm OK\"."
    }
}
