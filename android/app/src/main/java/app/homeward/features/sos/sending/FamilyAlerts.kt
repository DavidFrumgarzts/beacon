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
enum class AlertKind(val key: String, val what: String) { // `what` = how the People screen names it, as on the iPhone
    Sos("sos", "SOS"), Ok("ok", "I'm OK"), Ended("ended", "SOS is over"),
    // Sent by themselves (features/watch):
    Danger("danger", "Walked into an area marked dangerous"), Still("still", "Hasn't moved for 5 minutes"), Late("late", "Didn't finish the route in time");

    val automatic: Boolean get() = this == Danger || this == Still || this == Late
}

@Serializable
data class FamilyAlert(
    val kind: AlertKind, val tripId: String, val incidentId: String?, val name: String, val message: String? = null,
    val lat: Double? = null, val lng: Double? = null, val createdAtMillis: Long, val id: String = UUID.randomUUID().toString(),
    // Automatic alerts only. Every new field needs a default: one alert that can't be read loses the whole queue.
    val place: String? = null, val police: String? = null, val minutes: Int? = null,
)

// The last alert that went out (or was given up on), in the iPhone's words: "Sent to 2", "Nobody has alerts on yet".
@Serializable
data class LastAlert(val what: String, val at: Long, val status: String)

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

// The server's answer: sent, refused for good (asking again can't help; TooMany = today's limit), or try again later.
sealed interface AlertAnswer {
    data class Sent(val phones: Int) : AlertAnswer
    data object Refused : AlertAnswer
    data object TooMany : AlertAnswer
    data object TryLater : AlertAnswer
}

// Push alerts to her people who opened the family link and turned on alerts (the alertFamily Cloud Function).
// The Android twin of web/live/js/notify.js and iOS FamilyAlerts.swift. Beacon sends no text messages.
// An SOS and "it's over" are saved to a file first, so they survive the app closing, and go in order when there is
// internet. Automatic alerts wait in the same file but go out on their own: each group has its own lock and its own
// order, so one that can't go, or is being sent right now, never holds back an SOS. "I'm OK" never waits: arriving hours late, it would say she is fine when she may not be.
// No Android or Firebase here; tested in FamilyAlertsTest.
class FamilyAlerts(
    private val file: File,
    private val online: () -> Boolean,
    private val tripSaved: () -> Boolean,   // the server refuses alerts for a trip it doesn't have yet
    private val testMode: () -> Boolean,    // debug builds only: nothing is sent
    private val call: suspend (FamilyAlert) -> AlertAnswer,
    private val now: () -> Long = System::currentTimeMillis,
    private val lastFile: File? = null,     // remembers the last alert for the People screen
) {
    private val _sos = MutableStateFlow<AlertStatus>(AlertStatus.NotSent)
    private val _ended = MutableStateFlow<AlertStatus>(AlertStatus.NotSent)
    val sos: StateFlow<AlertStatus> = _sos       // the current SOS's alert
    val ended: StateFlow<AlertStatus> = _ended   // its "it's over" alert
    private var current: String? = null          // the incident those two are about
    private val sendingSos = Mutex()             // SOS and "it's over"
    private val sendingAutomatic = Mutex()
    private val json = Json { ignoreUnknownKeys = true }
    private val _last = MutableStateFlow(runCatching { json.decodeFromString<LastAlert>(lastFile!!.readText()) }.getOrNull())
    val last: StateFlow<LastAlert?> = _last
    private val _waitingFor = MutableStateFlow(waiting().firstOrNull()?.kind)
    val waitingFor: StateFlow<AlertKind?> = _waitingFor // the first alert still on this phone

    suspend fun send(alert: FamilyAlert): AlertStatus {
        if (alert.kind == AlertKind.Ok) return sendNow(alert)
        if (alert.kind == AlertKind.Sos) { current = alert.incidentId; _ended.value = AlertStatus.NotSent }
        if (testMode()) return AlertStatus.TestMode.also { show(alert, it); remember(alert, TEST) }
        show(alert, AlertStatus.Sending)
        change { it + alert }
        val done = flush(alert.kind.automatic)
        return when (alert.kind) {
            AlertKind.Sos -> _sos.value
            AlertKind.Ended -> _ended.value
            else -> done[alert.id] ?: AlertStatus.Waiting
        }
    }

    private suspend fun sendNow(alert: FamilyAlert): AlertStatus = when {
        testMode() -> AlertStatus.TestMode.also { remember(alert, TEST) }
        !online() -> AlertStatus.Offline
        !tripSaved() -> AlertStatus.Nobody // no link was ever shared, so nobody can have alerts on
        else -> when (val answer = call(alert)) {
            is AlertAnswer.Sent -> reached(answer.phones).also { remember(alert, words(answer)) }
            AlertAnswer.Refused, AlertAnswer.TooMany -> AlertStatus.Nobody.also { remember(alert, words(answer)) }
            AlertAnswer.TryLater -> AlertStatus.Offline
        }
    }

    // Sends what is waiting: an SOS first, then the automatic alerts.
    suspend fun flush() {
        flush(automatic = false)
        flush(automatic = true)
    }

    // One group, oldest first. One that can't go yet holds back the ones after it, so "it's over" never arrives
    // before the SOS. Returns what happened to the ones that are done.
    private suspend fun flush(automatic: Boolean): Map<String, AlertStatus> = (if (automatic) sendingAutomatic else sendingSos).withLock {
        fun group() = waiting().filter { it.kind.automatic == automatic }
        val done = mutableMapOf<String, AlertStatus>()
        while (true) {
            val alert = group().firstOrNull() ?: break
            if (now() - alert.createdAtMillis > DAY_MILLIS) { done[alert.id] = finish(alert, AlertStatus.Nobody, "Not sent: no connection for a day"); continue }
            if (testMode() || !online() || !tripSaved()) { group().forEach { show(it, AlertStatus.Waiting) }; break }
            when (val answer = call(alert)) {
                is AlertAnswer.Sent -> done[alert.id] = finish(alert, reached(answer.phones), words(answer))
                AlertAnswer.Refused, AlertAnswer.TooMany -> done[alert.id] = finish(alert, AlertStatus.Nobody, words(answer))
                AlertAnswer.TryLater -> { group().forEach { show(it, AlertStatus.Waiting) }; break }
            }
        }
        done
    }

    fun waiting(): List<FamilyAlert> = synchronized(file) {
        runCatching { json.decodeFromString<List<FamilyAlert>>(file.readText()) }.getOrDefault(emptyList())
    }

    private fun reached(phones: Int) = if (phones > 0) AlertStatus.Sent(phones) else AlertStatus.Nobody
    private fun words(answer: AlertAnswer): String = when (answer) {
        is AlertAnswer.Sent -> if (answer.phones > 0) "Sent to ${answer.phones}" else "Nobody has alerts on yet"
        AlertAnswer.TooMany -> "Not sent: too many alerts today"
        else -> "Not sent"
    }
    private fun remember(alert: FamilyAlert, status: String) {
        val last = LastAlert(alert.kind.what, alert.createdAtMillis, status)
        _last.value = last
        lastFile?.let { f -> runCatching { f.writeText(json.encodeToString(last)) } }
    }
    private fun finish(alert: FamilyAlert, status: AlertStatus, words: String): AlertStatus {
        change { list -> list.filter { it.id != alert.id } }
        show(alert, status)
        remember(alert, words)
        return status
    }
    private fun change(to: (List<FamilyAlert>) -> List<FamilyAlert>) = synchronized(file) {
        val list = to(waiting())
        file.writeText(json.encodeToString(list))
        _waitingFor.value = list.firstOrNull()?.kind
    }
    // The SOS screens hear about the SOS and "it's over" only, never about an automatic alert.
    private fun show(alert: FamilyAlert, status: AlertStatus) {
        if (alert.incidentId != current) return
        when (alert.kind) {
            AlertKind.Sos -> _sos.value = status
            AlertKind.Ended -> _ended.value = status
            else -> Unit
        }
    }

    private companion object {
        const val DAY_MILLIS = 24 * 60 * 60_000L
        const val TEST = "Test mode: not sent"
    }
}
