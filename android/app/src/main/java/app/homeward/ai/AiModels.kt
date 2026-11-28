package app.homeward.ai

import app.homeward.BuildConfig
import com.google.firebase.Firebase
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.app
import com.google.firebase.appcheck.FirebaseAppCheck
import com.google.firebase.appcheck.debug.DebugAppCheckProviderFactory
import com.google.firebase.ai.GenerativeModel
import com.google.firebase.ai.InferenceMode
import com.google.firebase.ai.OnDeviceConfig
import com.google.firebase.ai.ai
import com.google.firebase.ai.type.GenerativeBackend
import com.google.firebase.ai.type.PublicPreviewAPI
import com.google.firebase.ai.type.Tool

// The two AI models the whole app uses. Every AI call in Homeward goes through one of these.
//
// 1. hybrid        -> runs ON THE PHONE (Gemini Nano) when it can, falls back to the cloud.
//                     Used for everything that must work with no signal: SOS message,
//                     reading safety photos, explaining red zones, picking a safe place.
// 2. cloudResearch -> CLOUD ONLY, with Google Search. Used once when you land to build the
//                     country safety pack (numbers, embassy, safe places, zones).
//                     The phone model can't search the web, so this part needs the cloud.
@OptIn(PublicPreviewAPI::class)
object AiModels {
    // Cloud model name. Check the Firebase console's model list if this name is rejected.
    const val CLOUD_MODEL = "gemini-3.5-flash-lite"

    // The hybrid model's cloud side is free: the Gemini Developer API's free tier, in a Firebase project of
    // its own with no billing account (BuildConfig.AI_*, from local.properties). It is a second FirebaseApp,
    // with its own App Check. Without those settings the main project is used with the same free backend.
    private val freeApp: FirebaseApp by lazy {
        if (BuildConfig.AI_API_KEY.isBlank() || BuildConfig.AI_APP_ID.isBlank()) return@lazy Firebase.app
        val options = FirebaseOptions.Builder().setApiKey(BuildConfig.AI_API_KEY).setApplicationId(BuildConfig.AI_APP_ID).setProjectId(BuildConfig.AI_PROJECT_ID).build()
        val context = Firebase.app.applicationContext
        val app = runCatching { FirebaseApp.getInstance(AI_APP) }.getOrElse { FirebaseApp.initializeApp(context, options, AI_APP) }
        FirebaseAppCheck.getInstance(app).installAppCheckProviderFactory(DebugAppCheckProviderFactory.getInstance())
        app
    }
    private const val AI_APP = "beacon-ai"

    // City research needs Google Search, which has no free quota, so it alone stays on the main project's
    // Agent Platform (Vertex AI) Gemini API, billed to the Google Cloud account. "global" is the only
    // location that has this model.
    private val backend = GenerativeBackend.agentPlatform("global")

    val hybrid: GenerativeModel by lazy {
        Firebase.ai(app = freeApp, backend = GenerativeBackend.googleAI()).generativeModel(
            modelName = CLOUD_MODEL,
            onDeviceConfig = OnDeviceConfig(mode = InferenceMode.PREFER_ON_DEVICE, maxOutputTokens = 300),
        )
    }

    val cloudResearch: GenerativeModel by lazy {
        Firebase.ai(backend = backend).generativeModel(
            modelName = CLOUD_MODEL,
            tools = listOf(Tool.googleSearch()),
        )
    }
}
