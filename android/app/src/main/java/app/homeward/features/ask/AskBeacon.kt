package app.homeward.features.ask

import android.util.Log
import app.homeward.ai.AiAnswer
import app.homeward.ai.AiModels
import app.homeward.ai.ask
import app.homeward.app.AppServices
import com.google.android.gms.tasks.Task
import com.google.firebase.Firebase
import com.google.firebase.auth.auth
import com.google.firebase.functions.FirebaseFunctions
import kotlinx.coroutines.suspendCancellableCoroutine
import java.util.Calendar
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume

// HYBRID AI: answers a question from the saved safety pack. Runs on the phone when it can
// (so it works with no signal) and falls back to the cloud. When the saved facts don't cover the question, the
// askBeacon function answers online with Gemini and Google Search (as the website and the iPhone do), given the
// same saved facts to copy. Never throws: if nothing can answer, plain key-word rules answer from the same saved
// facts (AskBeaconRules), marked "No AI".
object AskBeacon {
    private val GAVE_UP = Regex("""don['’]?t have that saved""", RegexOption.IGNORE_CASE)

    suspend fun answer(question: String, earlier: List<Pair<String, String>> = emptyList()): AiAnswer {
        val pack = AppServices.packHere() // far from the pack's city: the places around her and her country's numbers (nearhelp/)
        val here = AppServices.location.lastKnown()
        val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
        val prompt = AskBeaconPrompt.build(question, pack, here, hour, earlier)
        val ai = runCatching { AiModels.hybrid.ask(prompt) }.getOrNull()
        if (ai != null && ai.text.isNotBlank() && !GAVE_UP.containsMatchIn(ai.text) && !AskScope.isOffTopic(ai.text)) return ai
        // Online: Gemini with Google Search, given the facts part of the same prompt.
        if (AppServices.network.hasInternet()) {
            val city = here?.let { AppServices.hereAreas.cityAt(it) }
            val facts = prompt.substringAfter("FACTS").substringBefore("EARLIER IN THIS CHAT").trim()
            val chat = earlier.takeLast(2).joinToString("\n") { (q, a) -> "Traveler: $q\nBeacon: $a" }
            searched(question, city?.first ?: pack.city, city?.second ?: pack.country, facts, chat)?.let { return AiAnswer(it, ranOnDevice = false) }
        }
        // Off-topic gets the one fixed reply, but never someone who may be in trouble: the plain rules answer them.
        val off = ai != null && AskScope.isOffTopic(ai.text)
        if (off && !AskScope.isUrgent(question)) return AiAnswer(AskScope.OFF_TOPIC, ranOnDevice = ai!!.ranOnDevice)
        return if (ai == null || ai.text.isBlank() || off) AiAnswer(AskBeaconRules.answer(question, pack, here, hour), ranOnDevice = false, fromAi = false) else ai
    }

    // The askBeacon Cloud Function (us-central1, App Check enforced, capped per person and per day): null on any failure.
    private suspend fun searched(question: String, city: String, country: String, facts: String, earlier: String): String? = runCatching {
        if (Firebase.auth.currentUser == null) Firebase.auth.signInAnonymously().wait() ?: return null
        val data = FirebaseFunctions.getInstance("us-central1").getHttpsCallable("askBeacon").apply { setTimeout(45, TimeUnit.SECONDS) }
            .call(mapOf("question" to question, "city" to city, "country" to country, "facts" to facts, "earlier" to earlier)).wait()?.getData()
        ((data as? Map<*, *>)?.get("text") as? String)?.trim()?.takeIf { it.isNotBlank() }
    }.onFailure { Log.w("AskBeacon", "askBeacon failed: ${it.message}") }.getOrNull()

    private suspend fun <T> Task<T>.wait(): T? = suspendCancellableCoroutine { next ->
        addOnCompleteListener { task ->
            if (!task.isSuccessful) Log.w("AskBeacon", "Firebase call failed: ${task.exception?.message}")
            if (next.isActive) next.resume(if (task.isSuccessful) task.result else null)
        }
    }
}
