package app.homeward.ai

import android.graphics.Bitmap
import android.util.Log
import app.homeward.BuildConfig
import com.google.firebase.ai.GenerativeModel
import com.google.firebase.ai.type.content

// What every AI call returns: the text, and whether it ran on the phone or in the cloud.
// `fromAi` is false when no model answered and the text is a plain fallback from saved facts.
data class AiAnswer(val text: String, val ranOnDevice: Boolean, val fromAi: Boolean = true) {
}

// Ask a model a text-only question.
suspend fun GenerativeModel.ask(prompt: String): AiAnswer {
    val response = generateContent(prompt)
    return AiAnswer(response.text.orEmpty().trim(), response.logged())
}

// Ask a model about a photo (on-device needs a Bitmap, JPEG/PNG source).
suspend fun GenerativeModel.askAboutImage(image: Bitmap, prompt: String): AiAnswer {
    val response = generateContent(content { image(image); text(prompt) })
    return AiAnswer(response.text.orEmpty().trim(), response.logged())
}

// Debug builds write where each answer ran to Logcat (tag BeaconAI): never the question or the answer.
private fun com.google.firebase.ai.type.GenerateContentResponse.logged(): Boolean = isOnDevice().also {
    if (BuildConfig.DEBUG) Log.i("BeaconAI", if (it) "Answered on device" else "Answered in the cloud")
}

// inferenceSource is ON_DEVICE or IN_CLOUD. Compared as text so it keeps working
// if the enum's package moves between SDK betas.
private fun com.google.firebase.ai.type.GenerateContentResponse.isOnDevice(): Boolean =
    inferenceSource.toString() == "ON_DEVICE"
