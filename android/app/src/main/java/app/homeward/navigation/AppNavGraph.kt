package app.homeward.navigation

import android.net.Uri
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.navigation.NavType
import androidx.compose.runtime.remember
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import app.homeward.app.AppServices
import app.homeward.features.ask.AskBeaconScreen
import app.homeward.features.contacts.ContactsScreen
import app.homeward.features.home.HomeScreen
import app.homeward.features.incident.contracts.ActivationMethod
import app.homeward.features.incident.contracts.IncidentPhase
import app.homeward.features.onboarding.OnboardingFlow
import app.homeward.features.onboarding.StayStep
import app.homeward.features.walkroute.CurrentWalk
import app.homeward.features.walkroute.WalkToFinder
import app.homeward.features.scancheck.ScanScreen
import app.homeward.features.sos.SosComposeScreen
import app.homeward.features.sos.SosSentScreen

// Connects screens together: which button goes where.
// The two SOS screens follow the incident engine: while an SOS is being written the compose screen
// shows, once the alert is sent the "SOS sent" screen shows, whichever way the SOS was started.
@Composable
fun AppNavGraph() {
    val nav = rememberNavController()
    val incident by AppServices.incident.view.collectAsState()
    fun open(screen: Screen) = nav.navigate(screen.route) { popUpTo(Screen.Home.route); launchSingleTop = true }

    LaunchedEffect(incident.phase, incident.alertSent) {
        if (!AppServices.onboarding.isDone()) return@LaunchedEffect
        if (incident.phase == IncidentPhase.SosActive) CurrentWalk.backToCard() // after the SOS screen: the card, its clock untouched
        when {
            incident.phase == IncidentPhase.SosActive && !incident.alertSent -> open(Screen.SosCompose)
            incident.phase == IncidentPhase.SosActive || incident.phase == IncidentPhase.Resolved -> open(Screen.SosSent)
        }
    }

    // First launch starts with onboarding; after that, straight to Home.
    val home = "${Screen.Home.route}?place={place}&look={look}"
    // Opens Home with a recommended place blinking yellow (from Ask Beacon or a scan).
    fun showPlace(name: String) = nav.navigate("${Screen.Home.route}?place=${Uri.encode(name)}") { popUpTo(home) { inclusive = true } }
    // Opens Home with the map on another city Ask Beacon looked up, its areas to avoid in red.
    fun showCity(name: String) = nav.navigate("${Screen.Home.route}?look=${Uri.encode(name)}") { popUpTo(home) { inclusive = true } }
    // Opens Home with the map on the walk Ask Beacon just worked out.
    fun showWalk() {
        WalkToFinder.last?.let(CurrentWalk::show)
        nav.navigate(Screen.Home.route) { popUpTo(home) { inclusive = true } }
    }
    val start = if (AppServices.onboarding.isDone()) home else Screen.Onboarding.route
    NavHost(nav, startDestination = start) {
        composable(Screen.Onboarding.route) {
            OnboardingFlow(onFinished = { nav.navigate(Screen.Home.route) { popUpTo(Screen.Onboarding.route) { inclusive = true } } })
        }
        composable(home, arguments = listOf("place", "look").map { navArgument(it) { type = NavType.StringType; defaultValue = "" } }) { entry ->
            HomeScreen(
                // Held for 1.5 s: start the SOS (the effect above opens its screen). Already on: just open it.
                onSos = { if (incident.phase == IncidentPhase.SosActive) open(if (incident.alertSent) Screen.SosSent else Screen.SosCompose) else AppServices.incident.startSos(ActivationMethod.SosButton) },
                onEditContacts = { nav.navigate(Screen.Contacts.route) },
                onAsk = { question -> nav.navigate("${Screen.Ask.route}?q=${Uri.encode(question)}") },
                onScan = { nav.navigate(Screen.Scan.route) },
                onStay = { nav.navigate(Screen.Stay.route) },
                // Read once, then cleared: coming back to Home later must not blink the old place again.
                highlightName = remember(entry) { entry.arguments?.getString("place").orEmpty().also { entry.arguments?.putString("place", "") } },
                lookCity = remember(entry) { entry.arguments?.getString("look").orEmpty().also { entry.arguments?.putString("look", "") } },
            )
        }
        composable(Screen.SosCompose.route) { SosComposeScreen(onCancelled = { nav.popBackStack(Screen.Home.route, inclusive = false) }) }
        composable(Screen.SosSent.route) { SosSentScreen(onLeave = { nav.popBackStack(Screen.Home.route, inclusive = false) }) }
        composable(Screen.Scan.route) { ScanScreen(onBack = { nav.popBackStack() }, onShowPlace = { showPlace(it) }) }
        composable(Screen.Stay.route) { StayStep(onNext = { nav.popBackStack(Screen.Stay.route, inclusive = true) }, fromHome = true) }
        composable(Screen.Contacts.route) { ContactsScreen(onBack = { nav.popBackStack() }) }
        composable("${Screen.Ask.route}?q={q}", arguments = listOf(navArgument("q") { type = NavType.StringType; defaultValue = "" })) { entry ->
            AskBeaconScreen(firstQuestion = entry.arguments?.getString("q").orEmpty(), onBack = { nav.popBackStack() }, onShowPlace = { showPlace(it) }, onShowCity = { showCity(it) }, onShowWalk = { showWalk() })
        }
    }
}
