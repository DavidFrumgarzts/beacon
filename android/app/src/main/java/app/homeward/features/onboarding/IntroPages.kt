package app.homeward.features.onboarding

import androidx.compose.ui.graphics.Color
import app.homeward.design.HomewardColors

// PURE DATA: the four intro screens (Figma "Beacon onboarding (new look)", section "Onboarding v2, tinted"),
// in the same words, colors and numbers as the website (web/live/js/intro.js). Tested in IntroPagesTest.
// Each picture is up to three transparent layers stacked exactly; while she swipes they slide at different
// speeds, so the scene has depth. A screen asks for what it needs right there (`ask`, `needs`).
enum class IntroLayer(val speed: Float, val fadeDelayMs: Int) { // speed: extra slide, as a share of the screen's width per page of offset
    Objects(0f, 0),
    People(0.22f, 120),
    Traveler(0.42f, 240),
}

data class IntroPage(
    val art: String,             // the picture's name: res/drawable-nodpi/intro_<art>_<layer>.webp
    val layers: List<IntroLayer>, // back to front
    val tint: Color,             // the full-screen background
    val shape: Color,            // the flat shapes behind the picture, one step deeper than the tint
    val title: String,           // two lines
    val text: String,
    val description: String,     // what the picture shows, read out by TalkBack
    val ask: String? = null,     // the button's words when this screen asks for something; null = the plain next arrow
    val needs: IntroNeed? = null, // what the button asks for
)

// What a screen asks for, right there: the first for her location, the last leads into adding her people.
enum class IntroNeed { Location, People }

object IntroPages {
    private val threeLayers = listOf(IntroLayer.Objects, IntroLayer.People, IntroLayer.Traveler)

    val all = listOf(
        IntroPage("1_walk", threeLayers, HomewardColors.PrimaryTint, HomewardColors.PrimaryShape, "Walk back\nthe safe way",
            "Beacon marks the areas to avoid at night and walks you around them, on busy, lit streets.",
            "A traveler walks along a lit street; a dotted route curves around a red area.",
            ask = "Allow location", needs = IntroNeed.Location),
        IntroPage("2_nosignal", threeLayers, HomewardColors.AmberTint, HomewardColors.AmberShape, "Help that works\nwith no signal",
            "Police, hospitals and the way there are saved on your phone before you need them.",
            "She checks her phone at a bus stop with no signal; a big phone shows the saved way to a hospital."),
        // Red is only for SOS.
        IntroPage("4_sos", threeLayers, HomewardColors.RedTint, HomewardColors.RedShape, "One hold\nsends your SOS",
            "Your location goes to the people you trust, and the police number is one tap away.",
            "She holds up her phone beside a big SOS button; her people and an officer hurry to her."),
        // The family at home: the traveler is not in this picture. Last, because its button opens the contacts step.
        IntroPage("3_people", listOf(IntroLayer.Objects, IntroLayer.People), HomewardColors.GreenTint, HomewardColors.GreenShape, "Your people can\ncheck on you",
            "They ask how you are. Beacon answers for you with where you are, even when you can't.",
            "Her parents at home look at a phone together.",
            ask = "Add your people", needs = IntroNeed.People),
    )

    // When she refuses the location: shown under the text for a moment, then the intro goes on.
    const val LOCATION_OFF_NOTE = "Location is off. You can turn it on later in Settings."
    const val NOTE_MS = 1800L

    const val FADE_MS = 450 // each layer fades in over this long, one after another (IntroLayer.fadeDelayMs)

    // The background while she swipes: `position` is the pager's place (1.5 = halfway from screen 2 to 3).
    fun tintAt(position: Float): Color {
        val i = position.toInt().coerceIn(0, all.lastIndex)
        val t = (position - i).coerceIn(0f, 1f)
        val a = all[i].tint
        val b = all[minOf(all.lastIndex, i + 1)].tint
        return Color(a.red + (b.red - a.red) * t, a.green + (b.green - a.green) * t, a.blue + (b.blue - a.blue) * t)
    }

    // How far a layer of screen `page` is slid sideways, in pixels, when the pager is at `position`.
    fun slide(layer: IntroLayer, page: Int, position: Float, screenWidth: Float): Float =
        (page - position) * layer.speed * screenWidth

    // A screen's picture fades in once, the first time any of it comes into view.
    fun inView(page: Int, position: Float): Boolean = kotlin.math.abs(page - position) < 1f
}
