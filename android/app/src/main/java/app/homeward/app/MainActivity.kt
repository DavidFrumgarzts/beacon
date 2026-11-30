package app.homeward.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import app.homeward.ai.OnDeviceModelSetup
import app.homeward.design.HomewardTheme
import app.homeward.features.safetypack.PackUpdater
import app.homeward.features.watch.FamilyWatchLoop
import app.homeward.navigation.AppNavGraph
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// The app's only Activity. Starts the on-device model download and pack update (returning users;
// first launch does this in onboarding), then shows the screens. Permissions are asked in onboarding.
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        if (AppServices.onboarding.isDone()) {
            // Download Gemini Nano now, while there is wifi, so SOS works offline later.
            lifecycleScope.launch { OnDeviceModelSetup.ensureDownloaded { } }
            // Just landed and online? Build the safety pack for this city in the cloud and save it.
            lifecycleScope.launch { PackUpdater.updateIfNeeded(this@MainActivity) }
        }

        // The automatic alerts run while Beacon is open. Started again each time she comes back, so they also start
        // right after she allows location. On the first launch they wait until setup is done.
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.RESUMED) {
                while (!AppServices.onboarding.isDone()) delay(2_000)
                FamilyWatchLoop.run()
            }
        }

        setContent { HomewardTheme { AppNavGraph() } }
    }
}
