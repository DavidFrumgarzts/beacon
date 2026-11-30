package app.homeward.features.checkin

import app.homeward.app.AppServices
import app.homeward.features.sos.sending.AlertKind
import app.homeward.features.sos.sending.AlertStatus

// "I'm OK": a push alert to her people (with location only if she allowed it). Needs internet, and never waits.
object CheckInSender {
    suspend fun send(): AlertStatus {
        val here = if (AppServices.locationSharing.onCheckIn) AppServices.location.lastKnown() else null
        return AppServices.familyAlerts.send(AppServices.newAlert(AlertKind.Ok, here = here))
    }
}
