package app.homeward.features.onboarding

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.PrimaryButton

// The first thing a new user sees: one night in Lapa, on one screen, in the same words as the web app.
// The map shows the dangerous area and Beacon's way around it. Then setup starts.
// The story is based on news reports and the person is not named. Check the source before the pitch.
@Composable
fun StoryStep(onNext: () -> Unit) {
    Column(Modifier.fillMaxSize().background(HomewardColors.Background).systemBarsPadding()) {
        Row(Modifier.fillMaxWidth().padding(start = 24.dp, end = 12.dp, top = 12.dp), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Text("Lapa, Rio de Janeiro · 1:40 a.m.", style = HomewardType.Small)
            Text("Skip", style = HomewardType.Label, color = HomewardColors.TextMuted, modifier = Modifier.clickable(onClick = onNext).padding(12.dp))
        }

        StoryMap(withBeacon = true, Modifier.weight(1f).fillMaxWidth().padding(top = 10.dp))

        Column(
            Modifier.fillMaxWidth().background(HomewardColors.Background, RoundedCornerShape(topStart = 30.dp, topEnd = 30.dp)).padding(start = 24.dp, end = 24.dp, top = 24.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            Text(
                "An American tourist was walking back from a bar in Rio at night. His map took the quickest way, into a dangerous area, and never warned him. Beacon shows you the areas to avoid and walks you around them.",
                style = HomewardType.Heading,
            )
            PrimaryButton("Start with Beacon", onClick = onNext)
        }
    }
}
