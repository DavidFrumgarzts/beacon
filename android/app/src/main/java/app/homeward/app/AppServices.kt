package app.homeward.app

import android.content.Context
import app.homeward.contacts.TrustedContactsStore
import app.homeward.device.BatteryReader
import app.homeward.device.GeoPoint
import app.homeward.device.Haptics
import app.homeward.device.LocationReader
import app.homeward.device.LocationUpdates
import app.homeward.device.NetworkChecker
import app.homeward.features.checkin.LocationSharing
import app.homeward.features.incident.AndroidIncidentDeps
import app.homeward.features.incident.IncidentEngine
import app.homeward.features.nearhelp.NearHelp
import app.homeward.features.nearhelp.NearbyPlacesStore
import app.homeward.features.onboarding.OnboardingStore
import app.homeward.features.safetypack.SafetyPackBuilder
import app.homeward.features.safetypack.SafetyPackStore
import app.homeward.features.sos.SosMessageWriter
import app.homeward.features.stay.StayStore
import app.homeward.features.sos.sending.AlertFamilyCall
import app.homeward.features.sos.sending.AlertKind
import app.homeward.features.sos.sending.FamilyAlert
import app.homeward.features.sos.sending.FamilyAlerts
import app.homeward.features.sync.FirestoreCloud
import app.homeward.features.walkroute.CurrentWalk
import app.homeward.features.walkroute.StreetSaver
import app.homeward.features.walkroute.StreetStore
import app.homeward.features.watch.AlertPause
import app.homeward.features.watch.FamilyWatch
import app.homeward.features.sync.IncidentSync
import app.homeward.features.sync.TripStore
import app.homeward.profile.UserProfileStore
import app.homeward.testmode.TestMode
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import java.io.File

// One place that creates the app's shared objects. Screens ask AppServices for what they need,
// so to find "where does X come from?" you only ever look here.
object AppServices {
    private lateinit var appContext: Context
    fun init(context: Context) { appContext = context.applicationContext }

    // Lives as long as the app process: an SOS must outlive the screen that started it.
    private val appScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    val contacts by lazy { TrustedContactsStore(appContext) }
    val profile by lazy { UserProfileStore(appContext) }
    val sosLog by lazy { app.homeward.features.sos.SosLog(appContext) }
    val location by lazy { LocationReader(appContext) }
    val locationUpdates by lazy { LocationUpdates(appContext) }
    val compass by lazy { app.homeward.device.Compass(appContext) } // for the walking view
    val haptics by lazy { Haptics(appContext) }
    val network by lazy { NetworkChecker(appContext) }
    val battery by lazy { BatteryReader(appContext) }
    val packStore by lazy { SafetyPackStore(appContext) }
    val packBuilder by lazy { SafetyPackBuilder(packStore) }
    val sosWriter by lazy { SosMessageWriter() }
    val onboarding by lazy { OnboardingStore(appContext) }
    val locationSharing by lazy { LocationSharing(appContext) }
    val stay by lazy { StayStore(appContext) } // the place she is staying, saved in onboarding or on the Stay screen
    val streets by lazy { StreetStore(File(appContext.noBackupFilesDir, "streets")) } // saved streets: walking routes with no connection
    fun saveStreets(here: GeoPoint, home: GeoPoint?) { if (network.hasInternet()) appScope.launch { StreetSaver.saveIfNeeded(here, home) } }
    val hereAreas by lazy { app.homeward.features.cityareas.HereAreas(appContext) } // areas to avoid in her city, from researchAreas
    val nearby by lazy { NearbyPlacesStore(appContext) { network.hasInternet() } } // real places around her, far from the pack's city

    // The saved pack as it holds where she is now (nearhelp/NearHelp.packFor): far from its city, its places and
    // areas are left out, the places saved around her take their place, and the numbers are her country's.
    fun packHere(): app.homeward.features.safetypack.SafetyPack {
        val here = location.lastKnown()
        val pack = NearHelp.packFor(here, packStore.load(), here?.let { nearby.saved(it) }.orEmpty(), nearby.countryCode())
        return pack.copy(zones = pack.zones + hereAreas.zonesNear(here))
    }

    // The same for an SOS, which never uses another country's number or phrases (nearhelp/NearHelp.packForSos).
    fun packForSos(): app.homeward.features.safetypack.SafetyPack {
        val fix = location.lastFix()
        val fresh = fix != null && System.currentTimeMillis() - fix.takenAtMillis < SOS_FIX_FRESH_MILLIS
        return NearHelp.packForSos(fix?.point, fresh, packStore.load(), packStore.hasRealPack(), fix?.let { nearby.saved(it.point) }.orEmpty(), nearby.countryCode())
    }
    private const val SOS_FIX_FRESH_MILLIS = 30 * 60_000L // older than this, she may have flown since

    // Push alerts to her people. Nothing is sent in a debug build's test mode (never in release).
    val familyAlerts by lazy {
        FamilyAlerts(File(appContext.filesDir, "family_alerts.json"), online = { network.hasInternet() }, tripSaved = { trip.saved },
            testMode = { TestMode.isOn(appContext) }, call = AlertFamilyCall::send, lastFile = File(appContext.filesDir, "last_alert.json"))
    }
    fun newAlert(kind: AlertKind, incidentId: String? = null, message: String? = null, here: GeoPoint? = null) =
        FamilyAlert(kind, trip.tripId, incidentId, profile.load().displayName, message, here?.lat, here?.lng, System.currentTimeMillis())
    fun sendAlert(alert: FamilyAlert) { appScope.launch { familyAlerts.send(alert) } }
    fun flushAlerts() { appScope.launch { familyAlerts.flush() } }

    // Tries again every minute while something waits: "back online" can come before the connection really works.
    fun keepSendingAlerts() { appScope.launch { while (true) { delay(60_000); if (familyAlerts.waitingFor.value != null) familyAlerts.flush() } } }

    // The automatic alerts (features/watch): a red area, a stop of 5 minutes, a walk not finished in time.
    // They go only to people she added and gave her link to, and not while she has paused them.
    val alertPause by lazy { AlertPause(appContext) }
    val familyWatch by lazy {
        FamilyWatch(hasPeople = { contacts.all().isNotEmpty() }) { found ->
            if (trip.saved && !alertPause.paused.value) sendAlert(newAlert(found.kind, here = found.at)
                .copy(place = found.place, minutes = found.minutes, police = packForSos().police.takeIf { it.isNotBlank() }))
        }.also { watch -> appScope.launch { CurrentWalk.state.collect { watch.onWalk(it, System.currentTimeMillis()) } } }
    }

    // Mirrors an SOS to Firestore for the web family view, and makes the family link.
    private val trip by lazy { TripStore(appContext) }
    val incidentSync by lazy { IncidentSync(FirestoreCloud(), { trip.tripId }, { trip.shareId }, { trip.createdAtMillis }, onTripSaved = { trip.saved = true; flushAlerts() }) }

    // The incident engine: the state machine behind every SOS.
    val incident by lazy {
        IncidentEngine(appScope, AndroidIncidentDeps(appContext)).also { engine ->
            // Remember when an alert went out, so background work (scam research) stays quiet for a while.
            appScope.launch { engine.view.map { it.alertSent }.distinctUntilChanged().collect { sent -> if (sent) sosLog.markSent() } }
        }
    }
}
