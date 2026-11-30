package app.homeward.features.sos.sending

import android.util.Log
import com.google.firebase.functions.FirebaseFunctions
import com.google.firebase.functions.FirebaseFunctionsException
import com.google.firebase.functions.FirebaseFunctionsException.Code
import kotlinx.coroutines.suspendCancellableCoroutine
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume

// Asks the alertFamily Cloud Function (App Check enforced, capped per day) to send one push alert.
object AlertFamilyCall {
    private val FOR_GOOD = setOf(Code.INVALID_ARGUMENT, Code.PERMISSION_DENIED)

    suspend fun send(alert: FamilyAlert): AlertAnswer = suspendCancellableCoroutine { next ->
        val data = buildMap<String, Any> {
            put("kind", alert.kind.key); put("tripId", alert.tripId); put("name", alert.name)
            alert.message?.let { put("message", it) }
            if (alert.lat != null && alert.lng != null) { put("lat", alert.lat); put("lng", alert.lng) }
            alert.place?.let { put("place", it) }
            alert.police?.let { put("police", it) }
            alert.minutes?.let { put("minutes", it) }
        }
        FirebaseFunctions.getInstance("us-central1").getHttpsCallable("alertFamily").apply { setTimeout(20, TimeUnit.SECONDS) }
            .call(data).addOnCompleteListener { task ->
                val answer = when {
                    task.isSuccessful -> AlertAnswer.Sent(((task.result?.getData() as? Map<*, *>)?.get("sent") as? Number)?.toInt() ?: 0)
                    (task.exception as? FirebaseFunctionsException)?.code == Code.RESOURCE_EXHAUSTED -> AlertAnswer.TooMany
                    (task.exception as? FirebaseFunctionsException)?.code in FOR_GOOD -> AlertAnswer.Refused
                    else -> AlertAnswer.TryLater
                }
                if (!task.isSuccessful) Log.w("AlertFamily", "alertFamily failed: ${task.exception?.message}")
                if (next.isActive) next.resume(answer)
            }
    }
}
