package app.homeward.features.sos.sending

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File
import java.util.UUID

// The kinds of push alert this app sends; `key` is the name backend/functions/texts.js knows.
@Serializable
enum class AlertKind(val key: String) { Sos("sos"), Ok("ok"), Ended("ended") }

@Serializable
data class FamilyAlert(
    val kind: AlertKind, val tripId: String, val incidentId: String?, val name: String, val message: String? = null,
    val lat: Double? = null, val lng: Double? = null, val createdAtMillis: Long, val id: String = UUID.randomUUID().toString(),
)

// What really happened to an alert. Sent counts the phones the push service accepted it for; nobody can tell
// Beacon whether it was seen. Offline is "I'm OK" only: it was not sent and is not kept.
sealed interface AlertStatus {
    data object NotSent : AlertStatus
    data object Sending : AlertStatus
    data object Waiting : AlertStatus
    data object Offline : AlertStatus
    data object Nobody : AlertStatus
    data object TestMode : AlertStatus
    data class Sent(val phones: Int) : AlertStatus
}

// The server's answer: sent, refused for good (asking again can't help), or try again later.
sealed interface AlertAnswer {
    data class Sent(val phones: Int) : AlertAnswer
    data object Refused : AlertAnswer
    data object TryLater : AlertAnswer
}

// Push alerts to her people who opened the family link and turned on alerts (the alertFamily Cloud Function).
// The Android twin of web/live/js/notify.js and iOS FamilyAlerts.swift. Beacon sends no text messages.
// An SOS and "it's over" are saved to a file first, so they survive the app closing, and go in order when there is
// internet. "I'm OK" never waits: arriving hours late, it would say she is fine when she may not be.
// No Android or Firebase here; tested in FamilyAlertsTest.
class FamilyAlerts(
    private val file: File,
    private val online: () -> Boolean,
    private val tripSaved: () -> Boolean,   // the server refuses alerts for a trip it doesn't have yet
    private val testMode: () -> Boolean,    // debug builds only: nothing is sent
    private val call: suspend (FamilyAlert) -> AlertAnswer,
    private val now: () -> Long = System::currentTimeMillis,
) {
    private val _sos = MutableStateFlow<AlertStatus>(AlertStatus.NotSent)
    private val _ended = MutableStateFlow<AlertStatus>(AlertStatus.NotSent)
    val sos: StateFlow<AlertStatus> = _sos       // the current SOS's alert
    val ended: StateFlow<AlertStatus> = _ended   // its "it's over" alert
    private var current: String? = null          // the incident those two are about
    private val sending = Mutex()
    private val json = Json { ignoreUnknownKeys = true }

    suspend fun send(alert: FamilyAlert): AlertStatus {
        if (alert.kind == AlertKind.Ok) return sendNow(alert)
        if (alert.kind == AlertKind.Sos) { current = alert.incidentId; _ended.value = AlertStatus.NotSent }
        if (testMode()) return AlertStatus.TestMode.also { show(alert, it) }
        show(alert, AlertStatus.Sending)
        change { it + alert }
        flush()
        return (if (alert.kind == AlertKind.Sos) _sos else _ended).value
    }

    private suspend fun sendNow(alert: FamilyAlert): AlertStatus = when {
        testMode() -> AlertStatus.TestMode
        !online() -> AlertStatus.Offline
        !tripSaved() -> AlertStatus.Nobody // no link was ever shared, so nobody can have alerts on
        else -> when (val answer = call(alert)) {
            is AlertAnswer.Sent -> reached(answer.phones)
            AlertAnswer.Refused -> AlertStatus.Nobody
            AlertAnswer.TryLater -> AlertStatus.Offline
        }
    }

    // Sends what is waiting, oldest first. One that can't go yet holds back the ones after it, so "it's over"
    // never arrives before the SOS.
    suspend fun flush() = sending.withLock {
        while (true) {
            val alert = waiting().firstOrNull() ?: break
            if (now() - alert.createdAtMillis > DAY_MILLIS) { finish(alert, AlertStatus.Nobody); continue }
            if (testMode() || !online() || !tripSaved()) { waiting().forEach { show(it, AlertStatus.Waiting) }; break }
            when (val answer = call(alert)) {
                is AlertAnswer.Sent -> finish(alert, reached(answer.phones))
                AlertAnswer.Refused -> finish(alert, AlertStatus.Nobody)
                AlertAnswer.TryLater -> { waiting().forEach { show(it, AlertStatus.Waiting) }; break }
            }
        }
    }

    fun waiting(): List<FamilyAlert> = synchronized(file) {
        runCatching { json.decodeFromString<List<FamilyAlert>>(file.readText()) }.getOrDefault(emptyList())
    }

    private fun reached(phones: Int) = if (phones > 0) AlertStatus.Sent(phones) else AlertStatus.Nobody
    private fun finish(alert: FamilyAlert, status: AlertStatus) { change { list -> list.filter { it.id != alert.id } }; show(alert, status) }
    private fun change(to: (List<FamilyAlert>) -> List<FamilyAlert>) = synchronized(file) { file.writeText(json.encodeToString(to(waiting()))) }
    private fun show(alert: FamilyAlert, status: AlertStatus) {
        if (alert.incidentId != current) return
        if (alert.kind == AlertKind.Sos) _sos.value = status else _ended.value = status
    }

    private companion object { const val DAY_MILLIS = 24 * 60 * 60_000L }
}
