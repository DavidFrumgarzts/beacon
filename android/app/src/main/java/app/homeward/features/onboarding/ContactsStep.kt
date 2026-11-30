package app.homeward.features.onboarding

import android.content.Intent
import android.provider.ContactsContract.CommonDataKinds.Phone
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.EaseOut
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import app.homeward.R
import app.homeward.app.AppServices
import app.homeward.contacts.PhoneNumber
import app.homeward.contacts.TrustedContact
import app.homeward.design.HomewardColors
import app.homeward.design.HomewardType
import app.homeward.design.components.LinkButton
import app.homeward.design.components.PictureField
import app.homeward.design.components.PrimaryButton
import app.homeward.design.components.QuietButton
import app.homeward.features.contacts.PersonCard
import app.homeward.features.contacts.ShareLinkButton

// Her people, one question per screen, as on the website (web/live/js/onboard.js, people()): her first name,
// who should hear from her, their number, then the list of who is added. The family picture is on every one of
// them and gives a small bounce each time a person is added. "Continue" is only on the list, so she can't go on
// with nobody: an SOS that goes to nobody is worse than no app. The words and the order: PeopleAsk.kt.
// The list also shares the family link: her people must open it and turn on alerts to get her SOS.
@Composable
fun ContactsStep(onNext: () -> Unit) {
    val context = LocalContext.current
    var contacts by remember { mutableStateOf(AppServices.contacts.all()) }
    var q by remember { mutableStateOf(PeopleAsk.first(AppServices.profile.load().name, contacts.size)) }
    var typed by remember(q) { mutableStateOf(if (q == PeopleQuestion.Me) AppServices.profile.load().name else "") }
    var their by remember { mutableStateOf("") }   // the person being added, between "who" and "phone"
    var note by remember(q) { mutableStateOf("") }
    val cheer = remember { Animatable(0f) }        // 0 = at rest, 1 = the top of the bounce
    var cheers by remember { mutableIntStateOf(0) }
    LaunchedEffect(cheers) {
        if (cheers > 0) { cheer.snapTo(0f); cheer.animateTo(0f, keyframes { durationMillis = 700; 0f at 0; 1f at 245 using EaseOut; 0f at 700 }) }
    }

    fun save(list: List<TrustedContact>) { contacts = list; AppServices.contacts.save(list) }
    fun add(name: String, phone: String) { save(contacts + TrustedContact(name.trim(), PhoneNumber.clean(phone))); their = ""; cheers++; q = PeopleQuestion.List }

    // "Choose from contacts": Android's own contact picker. No contacts permission needed, Beacon only gets the
    // one person picked. A number with a country code is added straight away; any other goes to the number
    // question, so she can add the code.
    var pickedPhone by remember { mutableStateOf("") }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val uri = result.data?.data ?: return@rememberLauncherForActivityResult
        context.contentResolver.query(uri, arrayOf(Phone.DISPLAY_NAME, Phone.NUMBER), null, null, null)?.use { c ->
            if (!c.moveToFirst()) return@use
            val name = c.getString(0).orEmpty().ifBlank { c.getString(1).orEmpty() }
            val phone = c.getString(1).orEmpty()
            if (PhoneNumber.isValid(phone)) add(name, phone)
            else { their = name; pickedPhone = phone; q = PeopleQuestion.Phone }
        }
    }
    LaunchedEffect(q) { if (q == PeopleQuestion.Phone && pickedPhone.isNotEmpty()) { typed = pickedPhone; pickedPhone = ""; note = PeopleAsk.error(PeopleQuestion.Phone) } }

    val submit = {
        val v = typed.trim()
        when (q) {
            PeopleQuestion.Me -> if (v.isEmpty()) note = PeopleAsk.error(q) else {
                AppServices.profile.save(AppServices.profile.load().copy(name = v)); q = PeopleAsk.afterMe(contacts.size)
            }
            PeopleQuestion.Who -> if (v.isEmpty()) note = PeopleAsk.error(q) else { their = v; q = PeopleQuestion.Phone }
            PeopleQuestion.Phone -> if (!PhoneNumber.isValid(v)) note = PeopleAsk.error(q) else add(their, v)
            PeopleQuestion.List -> onNext()
        }
    }
    PeopleAsk.back(q)?.let { back -> BackHandler { q = back } }
    if (q == PeopleQuestion.List && contacts.isEmpty()) q = PeopleQuestion.Who // the last one was removed

    PictureStep(
        HomewardColors.GreenTint, HomewardColors.GreenShape, PeopleAsk.FAMILY_DESCRIPTION, scrolls = q == PeopleQuestion.List,
        picture = {
            Image(painterResource(R.drawable.intro_6_family), contentDescription = null,
                modifier = Modifier.fillMaxWidth().aspectRatio(INTRO_PICTURE_RATIO).graphicsLayer {
                    val s = 1f + 0.06f * cheer.value; scaleX = s; scaleY = s; translationY = -6.dp.toPx() * cheer.value
                })
        },
    ) {
        // Each new question slides in from the right.
        val slide = remember(q) { Animatable(0f) }
        LaunchedEffect(q) { slide.animateTo(1f, tween(320, easing = EaseOut)) }
        Column(Modifier.graphicsLayer { alpha = slide.value; translationX = 18.dp.toPx() * (1f - slide.value) }) {
            IntroWords(PeopleAsk.headline(q, their))
            Spacer(Modifier.height(20.dp))
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (q == PeopleQuestion.List) {
                    contacts.forEachIndexed { i, c -> PersonCard(c, i, onRemove = { save(contacts - c) }) }
                    ShareLinkButton()
                    PrimaryButton(PeopleAsk.button(q), onClick = submit)
                    QuietButton(PeopleAsk.MORE) { q = PeopleQuestion.Who }
                } else {
                    val focus = remember(q) { FocusRequester() }
                    LaunchedEffect(q) { runCatching { focus.requestFocus() } }
                    PictureField(
                        typed, { typed = it.take(80); note = "" }, PeopleAsk.hint(q), Modifier.focusRequester(focus),
                        says = when (q) { PeopleQuestion.Me -> "Your first name"; PeopleQuestion.Who -> "Their name"; else -> "Their phone number" },
                        keyboardOptions = if (q == PeopleQuestion.Phone) KeyboardOptions(keyboardType = KeyboardType.Phone, imeAction = ImeAction.Done)
                        else KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Done),
                        keyboardActions = KeyboardActions(onDone = { submit() }),
                    )
                    // What is wrong with what she typed, in one line; read out by TalkBack when it appears.
                    Box(Modifier.semantics { liveRegion = LiveRegionMode.Polite }) {
                        if (note.isNotEmpty()) Text(note, style = HomewardType.Small, color = HomewardColors.Red, modifier = Modifier.padding(horizontal = 2.dp))
                    }
                    PrimaryButton(PeopleAsk.button(q, their), onClick = submit)
                    if (q == PeopleQuestion.Who) QuietButton(PeopleAsk.PICK) { picker.launch(Intent(Intent.ACTION_PICK, Phone.CONTENT_URI)) }
                    PeopleAsk.back(q)?.let { back -> LinkButton("Back") { q = back } }
                }
            }
        }
    }
}
