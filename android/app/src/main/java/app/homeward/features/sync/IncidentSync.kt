package app.homeward.features.sync

import app.homeward.features.incident.IncidentState
import app.homeward.features.incident.contracts.LocationFix
import app.homeward.features.safetypack.SafetyPack
import app.homeward.features.sos.sending.MessageKind
import app.homeward.profile.UserProfile

// Mirrors an SOS to Firestore so trusted contacts can follow it in the web family view, and gives the
// engine the family link. Push alerts (sos/sending/FamilyAlerts) need the trip to be on the server first.
// Nothing is written before she shares the link or sends an alert. No Firebase in this file (see FirestoreCloud); tested in IncidentSyncTest.
class IncidentSync(
    private val cloud: IncidentCloud,
    private val tripId: () -> String,
    private val shareId: () -> String,
    private val tripCreatedAtMillis: () -> Long,
    private val onTripSaved: () -> Unit = {},
) {
    val status get() = cloud.status

    fun signIn() = cloud.signIn()

    // The link, for her message. Null until this phone has signed in once: a link that could never show
    // anything must not be sent.
    fun familyLink(): String? = cloud.uid()?.let { FamilyLink.of(shareId()) }

    // The link to share before any SOS, so her people can turn on alerts. Saves the trip and its share.
    // Null (and a sign-in for next time) until this phone has signed in once.
    fun makeFamilyLink(profile: UserProfile, pack: SafetyPack): String? {
        val uid = cloud.uid() ?: run { cloud.signIn(); return null }
        saveTrip(uid, profile, pack)
        return FamilyLink.of(shareId())
    }

    // The trip counts as saved once its share is too: the share is written second, and alerts need both.
    private fun saveTrip(uid: String, profile: UserProfile, pack: SafetyPack) {
        cloud.set("trips/${tripId()}", IncidentDocs.trip(uid, profile, pack, tripCreatedAtMillis()))
        cloud.set("shares/${shareId()}", IncidentDocs.share(uid, tripId(), tripCreatedAtMillis()), onTripSaved)
    }

    // Called for every step of an SOS: the alert, each update, low battery, ended.
    fun record(kind: MessageKind, state: IncidentState, fix: LocationFix?, pointsHeld: Int, batteryPercent: Int?, profile: UserProfile, pack: SafetyPack, nowMillis: Long, onSaved: () -> Unit = {}) {
        val uid = cloud.uid() ?: run { cloud.signIn(); return } // never signed in: nothing to attach the data to
        val incidentId = state.input?.sessionId ?: return
        val trip = tripId()
        // Order matters to the security rules: the trip must exist before its share and its incidents.
        saveTrip(uid, profile, pack)
        cloud.set("trips/$trip/incidents/$incidentId", IncidentDocs.incident(uid, trip, state, profile, pack, nowMillis, alertSentAtMillis = nowMillis.takeIf { kind == MessageKind.Alert }))
        cloud.set("trips/$trip/incidents/$incidentId/updates/$nowMillis-${kind.name.lowercase()}", IncidentDocs.update(uid, kind, fix, batteryPercent, pointsHeld, nowMillis), onSaved)
    }
}
