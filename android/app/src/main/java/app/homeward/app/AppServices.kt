package app.homeward.app

import android.content.Context
import app.homeward.contacts.TrustedContactsStore
import app.homeward.device.BatteryReader
import app.homeward.device.Haptics
import app.homeward.device.LocationReader
import app.homeward.device.LocationUpdates
import app.homeward.device.NetworkChecker
import app.homeward.device.SignalChecker
import app.homeward.features.checkin.LocationSharing
import app.homeward.features.incident.AndroidIncidentDeps
import app.homeward.features.incident.IncidentEngine
import app.homeward.features.nearhelp.NearHelp
import app.homeward.features.nearhelp.NearbyPlacesStore
import app.homeward.features.onboarding.OnboardingStore
import app.homeward.features.safetyphoto.OutboxSender
import app.homeward.features.safetyphoto.PhotoOutbox
import app.homeward.features.safetypack.SafetyPackBuilder
import app.homeward.features.safetypack.SafetyPackStore
import app.homeward.features.sos.SosMessageWriter
import app.homeward.features.stay.StayStore
import app.homeward.features.sos.sending.OutboxFlusher
import app.homeward.features.sos.sending.PushSender
import app.homeward.features.sos.sending.SmsGateway
import app.homeward.features.sos.sending.SmsSender
import app.homeward.features.sos.sending.SosDispatcher
import app.homeward.features.sos.sending.SosOutbox
import app.homeward.features.sos.sending.handOff
import app.homeward.features.sync.FirestoreCloud
import app.homeward.features.sync.IncidentSync
import app.homeward.features.sync.TripStore
import app.homeward.profile.UserProfileStore
import app.homeward.testmode.TestMode
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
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
    val haptics by lazy { Haptics(appContext) }
    val network by lazy { NetworkChecker(appContext) }
    val signal by lazy { SignalChecker(appContext) }
    val battery by lazy { BatteryReader(appContext) }
    val packStore by lazy { SafetyPackStore(appContext) }
    val packBuilder by lazy { SafetyPackBuilder(packStore) }
    val sosWriter by lazy { SosMessageWriter() }
    val photoOutbox by lazy { PhotoOutbox(appContext) }
    val onboarding by lazy { OnboardingStore(appContext) }
    val locationSharing by lazy { LocationSharing(appContext) }
    val stay by lazy { StayStore(appContext) } // the place she is staying, typed in onboarding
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

    // Texts: the real radio, unless a debug build is in "Test mode: no real SMS" (never in release).
    private val realSms by lazy { SmsSender(appContext) }
    val sms: SmsGateway get() = TestMode.smsGateway(appContext) ?: realSms

    // SOS texts wait in the outbox until the radio has taken them; the flusher reports back to the engine.
    val sosOutbox by lazy { SosOutbox(File(appContext.filesDir, "sos_outbox.json")) }
    private val sosFlusher by lazy {
        OutboxFlusher(sosOutbox, gateway = { sms }, canSend = { signal.canSendSms() }).also { flusher ->
            flusher.onChange = { entry -> incident.onOutboxChange(entry) }
        }
    }
    val sosDispatcher by lazy { SosDispatcher(sosOutbox, sosFlusher, PushSender(), hasInternet = { network.hasInternet() }) }

    // Mirrors an SOS to Firestore for the web family view, and makes the family link for the SMS.
    private val trip by lazy { TripStore(appContext) }
    val incidentSync by lazy { IncidentSync(FirestoreCloud(), { trip.tripId }, { trip.shareId }, { trip.createdAtMillis }) }

    // The incident engine: the state machine behind every SOS.
    val incident by lazy {
        IncidentEngine(appScope, AndroidIncidentDeps(appContext)).also { engine ->
            // Remember when an alert went out, so background work (scam research) stays quiet for a while.
            appScope.launch { engine.view.map { it.alertSent }.distinctUntilChanged().collect { sent -> if (sent) sosLog.markSent() } }
        }
    }

    val outboxSender by lazy { OutboxSender(photoOutbox, { contacts.all() }, { phone, text -> sms.handOff(phone, text) }) }
}
