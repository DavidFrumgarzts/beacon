# Beacon

## Inspiration

Our teammate David's sister traveled through India with no plan, no local numbers and often no signal. Nothing happened, but if it had, she couldn't have reached anyone, and her family wouldn't have known what to do.

Travel is a huge part of life: the world recorded [about 1.52 billion international tourists](https://www.hospitalitynet.org/news/4130515.html) in 2025. That same year, [only 69% of adults](https://news.gallup.com/poll/716918/global-safety-people-feel-secure-despite-national-concerns.aspx) across 140 countries and areas told Gallup they felt safe walking alone at night where they live. In an unfamiliar place, you may also have no signal, not speak the language and not know who to call. [Acute stress also impairs working memory](https://pubmed.ncbi.nlm.nih.gov/27371161/), so it's a hard time to work everything out.

Cloud AI can research a new city, but she can't reach it without internet. On-device AI can work offline, but it can't search the web. We built Beacon around **hybrid AI** so research done on hotel Wi-Fi can still help her when her signal is gone.

## What it does

Beacon is a travel safety app that prepares while she's online and keeps helping when she's offline. iPhone is our lead app, and we also built web and Android versions. On iPhone, Firebase AI Logic connects Apple's on-device model with Gemini in the cloud.

### Core features

| Feature | What it does | How hybrid AI helps |
|---|---|---|
| **City research** | Finds areas to avoid and common scams | The cloud researches while she's online. She can use the saved results later, even offline |
| **Ask Beacon** | Answers safety questions | With no signal, on-device AI can answer using saved areas, numbers and places. Online, Google Search can add current information |
| **SOS** | Turns a few words into a message for family, steps for her and a local phrase | On-device AI can make her message clear without internet. The alert to her family waits on the phone until Beacon is running and online |
| **Scam check** | Checks a photo, or compares a description with saved scams | Online, cloud AI can check a photo. Offline, she can still check against scams the cloud found earlier |
| **Hotel check** | Finds her hotel in a pasted booking and checks the distance to emergency care | On-device AI reads the private booking. Cloud area research only needs the city and country, so Beacon can prepare before she arrives |
| **Safe Walk** | Plans a walk around areas to avoid when possible | When Beacon's router plans the walk, on-device AI can shorten the directions, so she can spend less time looking at her phone |
| **"How is she?"** | Tells her family where she was last seen and whether she's in an area to avoid | When Beacon is open and online, her phone can reply, so she doesn't have to stop and type. Her location isn't sent to a cloud model |
| **Family SOS summary** | Explains what's happening in two sentences | Her family doesn't have to piece together updates. It runs in their browser, without using cloud AI quota |

Beacon also maps nearby hospitals, police stations and pharmacies. In supported cities, it marks places where police reports cluster.

### Why iPhone first

Beacon's hybrid AI needs an on-device model that's ready **before** she loses signal. On supported iPhones, Apple Intelligence provides one as part of the phone. Firebase AI Logic connects it to Gemini, so one app can use both.

| What iPhone offers | How Beacon uses it with hybrid AI | How it helps |
|---|---|---|
| **A model built into the phone** | Apple's model [downloads automatically](https://firebase.google.com/docs/ai-logic/hybrid/ios/get-started) when Apple Intelligence is turned on, so Beacon doesn't need to add its own | Once it's ready, she doesn't need another AI download before going offline |
| **Apple's model and Gemini in one SDK** | Firebase's `hybridModel` tries Apple's model first, then Gemini | She doesn't have to choose a model. Apple's can help with no signal, and Gemini can help online when Apple's can't |
| **A model made for small language jobs** | [Apple designed it](https://machinelearning.apple.com/research/apple-foundation-models-2025-updates) for jobs like summarizing, finding details and improving text. Beacon uses it to clean up SOS notes, read bookings and shorten directions | She has less to type and read |
| **Answers as Swift data** | With `@Generable`, the booking reader returns six set fields | Beacon can use her hotel and city without asking her to type them again |
| **Private AI with no inference cost** | Real bookings, "How is she?" and Safe Walk notes only use Apple's model for AI | These jobs don't share private details with a cloud model or use cloud AI quota |
| **Help outside the app** | Live Activities show SOS and Safe Walk on the Lock Screen and Dynamic Island, and update while Beacon is open. Widgets, shortcuts and Control Center open Beacon | She can get back to help quickly. Opening SOS never sends it |

**We designed around the limits.** In Firebase's iPhone SDK, on-device requests are [text only, can't exceed 4,096 tokens and only run while the app is open](https://firebase.google.com/docs/ai-logic/hybrid/ios/get-started). Beacon sends short sets of facts, uses Gemini for photos and uses code for safety alerts. Without Apple Intelligence, she can still use Gemini online and saved facts offline.

### Our Rio example use case

We created this example after learning about a real incident involving a traveler in Rio de Janeiro. Out of respect for them and the people who love them, we don't name them or describe what happened. Noa, her message and her situation are fictional, and this isn't a retelling.

**While Noa is online,** Beacon saves Rio's emergency numbers, areas to avoid and places to get help.

**Later, she loses internet and feels unsafe.** She can:

- Ask, "Where can I get help?" and get an answer based on the saved places
- Type "I think someone is following me" in SOS and get a clear message, steps to follow and a Portuguese phrase to show someone nearby
- Keep the alert on the phone and send it once Beacon is running and online. If she has cell service, she can call

**When she's back online,** waiting SOS updates sync, and her family can follow them on a live map.

![A short SOS note becomes a clear message for family, steps for the traveler and a phrase for someone nearby](devpost/2-sos-three-outputs.png)

*Our Rio example use case. Noa, her note and the sample wording are fictional.*

## How we built it

### Hybrid AI architecture

Beacon works in four phases. Each one prepares something the next one needs.

![Beacon researches online, saves the results, helps offline and syncs when the signal returns](devpost/1-hybrid-over-time.png)

*What happens before, during and after she loses signal.*

**1. Online: research**

- `researchAreas` uses Gemini 3.8 Flash with Google Search to find recent reports in English and the local language.
- Gemini 3.5 Flash-Lite turns them into a list. Code checks the sources, and OpenStreetMap provides locations and shapes.
- Firebase AI Logic finds common scams.

**2. On her device: save**

- Beacon saves the results, so using them later doesn't need another cloud request.
- For each question, it picks emergency numbers, areas and their hours, the five nearest open places, six local phrases and the last two exchanges.
- This short prompt is designed for Firebase's on-device limits: [4,096 tokens on iPhone](https://firebase.google.com/docs/ai-logic/hybrid/ios/get-started), [4,000 on Android](https://firebase.google.com/docs/ai-logic/hybrid/android/get-started) and [9,216 on web](https://firebase.google.com/docs/ai-logic/hybrid/web/get-started).

**3. Offline: help**

- **Ask Beacon:** On iPhone, it tries Apple's model with those facts. If they don't cover her question and she's online, `askBeacon` can search. The hybrid model and saved rules come next.
- **SOS:** Hybrid AI tries the device first and turns her note into one or two clear sentences. Code adds the location, time, police number and family link.
- **Safety steps:** Code chooses the steps, phrase and nearest open place, so they don't depend on a model.

**4. Back online: sync**

- Firestore sends the SOS updates saved on her phone.
- After a gap, her family gets her latest location and the number of recorded points, not a flood of old alerts.

### What Beacon saves

| Saved data | When it's updated | How it helps |
|---|---|---|
| **Areas to avoid** | By city. Checked again after 14 days online, or an hour after a failed try | She can still use them offline, even after 14 days |
| **Shared city research** | Firestore keeps it for 14 days, or 6 hours if Search didn't run | The next traveler can use it without a new search |
| **Common scams** | By city. Online, Beacon can look for new ones after a day | She can compare a description with them offline |
| **Places to get help** | Within 2.5 km. Updated after she moves more than 1.5 km from the center | She can still find police stations, hospitals and pharmacies |
| **Police-data areas** | In supported cities, up to 20 map squares of about 2 km. Updated after 7 days | The map can still mark areas where reports cluster |
| **SOS updates** | Kept on her phone until Firestore can sync | Losing signal doesn't mean losing the update |
| **Family update** | Encrypted in Firestore about every 5 minutes, or after 2 minutes if she's moved, while Beacon is open and online | Her family can see where she was last seen if her phone goes offline |
| **On-device model** | Managed by Apple Intelligence, Chrome or Android | Once ready, it can answer without internet |

### "How is she?"

- Her family's browser sends the question and its public key through Firestore.
- On-device AI turns her latest location, recent walk and nearby areas to avoid into a short update.
- Her phone encrypts it with P-256 ECDH and AES-256-GCM. Firestore can't read it. Only the browser that asked can open it.
- Beacon must be open and connected. Each browser can get a new location once every 5 minutes, and she can pause updates.

![Her family's question goes to her device, which writes an update, encrypts it and sends it back](devpost/3-how-is-she.png)

*Her family gets an update without her having to type, and the server can't read it.*

### Architecture

- **AI:** Firebase AI Logic, Apple Foundation Models, Gemini Nano, Gemini 3.5 Flash-Lite and Gemini 3.8 Flash
- **iPhone:** SwiftUI, MapKit, ActivityKit, WidgetKit and CryptoKit
- **Web and Android:** JavaScript with Leaflet, and Jetpack Compose
- **Backend:** Cloud Functions, Firestore, Anonymous Authentication, App Check and Secret Manager

![Beacon's apps, the Firebase AI project and the main Firebase project](devpost/4-architecture.png)

*System architecture. Hybrid AI has its own Firebase project, separate from family data.*

---

# Judging Notes

## 🧠 Technological Implementation

The best place to run AI can change when her signal does. Firebase AI Logic lets us choose for each job, based on what she needs.

![Beacon's eight AI jobs, grouped by where they run, with how each one helps](devpost/0-iphone-night.png)

*Where each AI job runs on iPhone, and how it helps. Her family's summary runs in their browser.*

WHY EACH JOB RUNS WHERE IT DOES

| What the docs say | What Beacon does | How it helps her |
|---|---|---|
| [Google Search doesn't work with on-device models](https://firebase.google.com/docs/ai-logic/hybrid/web/get-started) | The cloud searches early, and Beacon saves the areas it finds | She can use recent research after she loses signal |
| On-device AI has [no inference cost](https://firebase.google.com/docs/ai-logic/hybrid/ios/get-started) | The family's browser can refresh the summary after new updates, up to once every 20 seconds | Her family can get a fresh summary without using cloud AI quota |
| The on-device model may not be ready | iPhone checks `SystemLanguageModel` availability before device-only jobs. Web checks `LanguageModel.availability()`. If the model isn't ready, Beacon uses saved facts or a template | She still gets help right away, and private data stays out of the cloud model |

HYBRID MODES

- **iPhone:** The SDK [tries only one model](https://firebase.google.com/docs/ai-logic/hybrid/ios/get-started) unless the app sets up a hybrid one. We use `hybridModel(primary: .systemModel(), secondary: .geminiModel(...))` for device-first jobs, and one model for device-only or cloud-only jobs.
- **Device first (`PREFER_ON_DEVICE`):** Ask Beacon and SOS can work offline or use the cloud. Web and Android also check photos this way. iPhone uses cloud AI for photos.
- **Device only (`ONLY_ON_DEVICE`):** "How is she?", real booking emails, Safe Walk notes and the family's SOS summary never use a cloud model, even online.
- **Cloud only (`ONLY_IN_CLOUD`):** City scams need a larger model's knowledge. Beacon saves them for later.
- **Safe default:** On iPhone and web, a job without a mode uses `ONLY_ON_DEVICE`, so private data isn't sent to a cloud model by mistake.

STRUCTURED OUTPUT

- **One format, two models:** The booking reader needs the same six fields from either model. iPhone uses a `@Generable` Swift type. Web passes one JSON schema to both models, through `responseConstraint` and `responseJsonSchema`. Only our made-up sample booking can use the cloud.

CHECKS

- **Made-up details:** Code adds the emergency number and location to SOS, so the model isn't asked to supply them. A family summary isn't shown if it names a listed crime she didn't mention, or a phone number that isn't in the facts.
- **Weak sources:** An area found through Search is only kept if a web page supports the sentence that names it. The full report also needs at least two sites.
- **Unfair labels:** Beacon leaves out outlines larger than 6 km² and descriptions that use listed words about who lives there, such as ethnicity, religion or poverty.
- **Where AI ran:** We get this from the SDK's response, not the mode we requested. Travelers just see the answer. On iPhone, in a debug build with `-showAi YES`, **AI in Beacon** shows each job's mode, the reason for it and where the last 20 logged results came from. It doesn't save questions or answers.

TESTING

- **On-device AI:** In Chrome, Ask Beacon, the booking reader and a sign photo ran with Gemini Nano. In the iPhone simulator, the SDK reported that Apple's model answered Ask Beacon, wrote an SOS message and replied to "How is she?". That reply used device-only mode, was saved through Firestore and appeared on the family page. We haven't tested on-device AI on a physical phone yet.
- **Map areas:** In the iPhone simulator, Beacon loaded Chicago police data and drew areas where reports cluster. Code chooses them from 150 m squares. Each needs at least five reports and has to rank in about the top 5% of squares with reports. We haven't tested live AI research all the way to the iPhone map.
- **Automated tests:** In a full run on November 30, all 495 web, Android and Cloud Functions tests passed. After later changes, we reran the iPhone and web unit tests that day, and all 197 iPhone tests and 235 web tests passed.

## 💡 Quality of the Idea

Beacon uses hybrid AI **over time**. The cloud's work this afternoon can help on-device AI answer a question tonight, even with no signal.

WHY IT NEEDS BOTH

- **Cloud AI only:** Answers stop when her internet does. Her booking emails, location and walking route would also have to go to a cloud model.
- **On-device AI only:** It can't search for current information about a new city.
- **Hybrid AI:** The cloud finds the information, Beacon saves it, and the device helps her use it later.

WHAT MAKES IT DIFFERENT

- **Her booking helps Beacon prepare.** On-device AI finds her destination without sharing the email with a cloud model. Cloud research only needs the city and country, so it can finish before she lands.
- **Her phone can reply for her.** Her family gets an update without her having to stop and type. Encryption keeps it private, and the latest saved update is still there if her phone goes offline.
- **It helps on both sides.** On-device AI helps her write an SOS, then helps her family understand it. They can focus on what to do instead of piecing together updates.

## 🎨 Design

Every screen asks one question: does this leave a frightened person with fewer decisions?

ONE NOTE, THREE KINDS OF HELP

- **For her family:** a clear message with the time, her location when available and what to do next
- **For her:** a call button, the nearest open place to get help and three short steps for her situation
- **For someone nearby:** a large local phrase when one is saved, so she doesn't have to translate

CLEAR UNDER PRESSURE

- **No waiting:** Her own words are ready to send while hybrid AI makes them clearer.
- **Clear status:** "Not sent yet" and the number of waiting location points show that her family may not have the update. She can call instead.
- **No app for family:** A private link opens the map, summary and next steps in a browser.

WHAT THE DEMO SHOWS

**[UPDATE AFTER FILMING]**

1. Online, Beacon researches a city and saves the results.
2. Offline, on-device AI uses those results to answer a question.
3. SOS turns a few words into a clear message, steps and a local phrase.
4. Back online, the waiting SOS update appears on her family's map.
5. Her family taps "How is she?" and gets an update without her typing.

## 🌍 Potential Impact

Beacon is for people in unfamiliar places, especially if they're alone, out at night or often offline. It's also for family members who can see a dot on a map but don't know what's happening.

THE NEED

- **More people traveling:** About 1.52 billion international tourists in 2025 means many people in unfamiliar places. It doesn't tell us how many needed help.
- **Help abroad:** In the year to March 2015, the UK Foreign Office gave serious consular help to [17,058 people](https://www.gov.uk/government/news/17000-british-nationals-abroad-supported-by-foreign-office-last-year), for many kinds of problems.

HOW IT SCALES

- **New cities:** Beacon can research a city when someone needs it, so we don't have to write a guide first.
- **Lower cost:** Travelers can share recent area research, and on-device answers don't use cloud AI quota.
- **Daily limits:** `researchAreas` can start Google Search research for 20 cities a day. `askBeacon` allows 30 tries per person and 100 in total. Past that limit, Ask Beacon can still use hybrid AI.

LIMITS

- **Safety:** An unmarked street isn't always safe. AI can make mistakes, and scams from a model's general knowledge may not be checked. Emergency numbers can be wrong near a border or when saved data is out of date, so check them before a trip.
- **Offline:** AI needs a supported device and a ready model. Without one, Beacon uses saved facts and pre-written help. Beacon sends no text messages. Alerts to family, live SOS updates and "How is she?" need internet. On iPhone, new walks work offline where Beacon has saved the streets. Other new walks need internet. An SOS made offline waits until Beacon is running and online.
- **Privacy:** "Device only" describes where AI runs. Maps and address searches still use online services. When Ask Beacon, SOS or a photo check uses cloud AI, it sends what that job needs, such as recent chat, nearby places, her name or the photo. On the Gemini Developer API's free tier, Google may use what's sent to improve its products.
- **Family sharing:** Live SOS updates aren't end-to-end encrypted. Anyone with the full family link can open saved updates.

## 🔧 Google APIs

Firebase AI Logic powers Beacon's hybrid AI. Other Google tools help it find information, save it and get help to her family.

WHAT EACH ONE MAKES POSSIBLE

| Google technology | How Beacon uses it | Why it matters |
|---|---|---|
| **Firebase AI Logic** | Connects Apple's on-device model or Gemini Nano with Gemini in the cloud | Each job can work offline, stay private or use a larger model, based on what it needs |
| **Gemini Nano** | On-device AI in Chrome and on supported Android phones | Brings offline AI to web and Android, once the model is ready |
| **Gemini 3.5 Flash-Lite** | Hybrid AI's cloud model, city scams and research lists | Helps when the device can't answer, and has wider knowledge |
| **Gemini 3.8 Flash + Google Search** | City research and live answers | Finds current information that on-device AI can't look up |
| **Agent Platform + Google Search** | Android city packs, through Firebase AI Logic | Prepares city information before it's needed |
| **Cloud Functions** | Research, live answers and family alerts | Keeps server keys out of the apps and limits daily searches |
| **Firestore + Security Rules** | Offline SOS updates, shared research and family data | Keeps SOS updates until they can sync, and controls who can access each trip |
| **Firebase Authentication** | Anonymous sign-in | She can get started without making an account |
| **App Check + reCAPTCHA Enterprise** | Checks requests to AI Logic and our functions | Helps stop other apps from using up our limits |
| **Cloud Messaging** | Browser alerts for family | Family can get alerts without installing an app |
| **Remote Config** | Can change the web app's cloud model | We can update the model without a new release |
| **Secret Manager** | Stores the Gemini server key | Keeps the key out of our apps and repo |
| **Firebase Hosting** | Web app and family page | They open in a browser with nothing to install |
| **Gmail API + Google Identity Services** | On web, finds booking emails with read-only access (approved test accounts for now) | She doesn't have to search for and paste the booking |
| **Google Maps links** | Shared locations and driving directions | Family can open her location in a map they know |
| **Google Fonts** | Fonts for the web app | Keeps the web app's text consistent and easy to read |

WORKAROUNDS

| What got in the way | What we built | How it helps |
|---|---|---|
| **Gemini often skipped Search when we asked for JSON** | Gemini 3.8 Flash searches first, we check for web pages, and Flash-Lite makes the list | Each area found through Search has a web source behind it |
| **Our hybrid AI project returned a 429 error for Search** | Search runs separately from hybrid AI, with daily limits on our Cloud Functions | When live search reaches its limit, Ask Beacon can still use hybrid AI |
| **The iPhone SDK doesn't have `InferenceMode`** | We use its `hybridModel`, `systemModel` and `geminiModel` for the same three choices | Offline and private jobs can follow the same rules on iPhone |
| **Google Routes' terms didn't fit offline maps when we checked on November 25.** They didn't let us save directions or show routes on another company's map | We built an OpenStreetMap router. Each meter in an area to avoid counts as 25, and lit streets cost less | New routes avoid these areas when possible |
| **On-device AI can't run in the background** | While it's open, Beacon saves encrypted updates. Code handles safety alerts | Her last saved update stays available if her phone goes offline, and alerts don't wait for a model |
| **Gmail is online, but bookings are private** | On web, Gmail finds the email. On iPhone, she can paste it. Only on-device AI can read a real booking | She doesn't have to type out the details, and they never go to a cloud model |

---

## Challenges we ran into

**1. Making sure Gemini really searched**

- When we asked for JSON, Gemini often answered from memory, and the list still looked believable.
- We now search first and make the list second. Code rejects reports with no web pages and uses Google's grounding data to match areas to sources.

**2. Fitting a city into a small prompt**

- On-device models can't use Google Search, and Firebase limits each iPhone request to 4,096 tokens.
- We save up to eight researched areas per city, then pick the facts she's most likely to need.

**3. Making hybrid AI work across different SDKs**

- Web and Android use inference modes. iPhone uses separate model types.
- We wrote one plan for each job and adapted it to each SDK.

**4. Catching up after losing signal**

- Sending every missed location would flood her family with old information.
- We send one update with her latest location and the number of recorded points.

## Accomplishments that we're proud of

- **Research that still helps offline:** what the cloud finds this afternoon can help her phone answer a question tonight.
- **Apple's model and Gemini in one iPhone app:** Firebase AI Logic lets each job work offline, stay private or use the cloud, based on what it needs.
- **Less to do in an emergency:** one short note becomes a message, steps and a local phrase.
- **Private family updates:** her phone can reply for her, and our server can't read the answer.

## What we learned

- **Hybrid AI works over time.** We stopped asking only "cloud or device?" and started asking "what should the cloud do before she loses signal?"
- **What we save matters as much as the model.** Offline AI needs the right facts to help in a new city.
- **Small AI jobs are best in an emergency.** AI can make a rushed note clear, but it shouldn't have to guess a phone number.

## What's next for Beacon

- **Real phones:** test every on-device job in airplane mode, and measure speed and reliability.
- **Travelers and families:** see how quickly people get help and whether they understand each alert's status. **[ADD A REAL TESTER QUOTE WITH PERMISSION, OR DELETE THIS NOTE.]**
- **Safety experts:** review the steps, phrases and areas to avoid.
- **Every platform:** bring all features to each app, with on-device photo checks where the SDK supports them.

## What we built during the hackathon

Beacon is a new project, and its first commit was on November 24, 2026. During the hackathon, we built all three apps, the family page, the backend and the hybrid AI features. We used open-source libraries, OpenStreetMap and other public data, and AI coding tools including Claude Code. **[TEAM: confirm that no earlier code or assets were reused. If any were, list them here.]**

Team: David Frumgarzts, Alwis Lim and Julia.

## Built with

firebase-ai-logic, gemini, gemini-nano, google-search, firebase, cloud-firestore, cloud-functions, firebase-authentication, firebase-cloud-messaging, firebase-app-check, firebase-remote-config, firebase-hosting, recaptcha-enterprise, secret-manager, gmail-api, google-identity-services, apple-foundation-models, swift, swiftui, activitykit, widgetkit, mapkit, kotlin, jetpack-compose, javascript, leaflet, openstreetmap

## Try it out

- **Live app:** https://homeward-6999c.web.app
- **Code:** https://github.com/DavidFrumgarzts/beacon
- **Video:** **[ADD THE PUBLIC YOUTUBE LINK, 3 MINUTES OR LESS]**

**Test hybrid AI on iPhone**

1. Follow the [iPhone setup steps](https://github.com/DavidFrumgarzts/beacon#2-iphone-start-here). You'll use your own free Firebase project, one config file (`BeaconAI-Info.plist`) and an App Check debug token. You don't need a backend or billing account.
2. For on-device answers, use a supported iPhone with Apple Intelligence turned on and ready. You can test the cloud side in the simulator.
3. In Xcode, add `-showAi YES` in **Product → Scheme → Edit Scheme → Run → Arguments**, then run Beacon.
4. While online, scan a photo of a made-up price sign. **More → AI in Beacon** should list it as **Cloud**.
5. Turn on airplane mode, turn off Wi-Fi and ask a safety question. The new entry should say **On device**. We haven't tested this step on a physical iPhone yet.

**Test hybrid AI in Chrome (nothing to build)**

1. In desktop Chrome 139 or later, open `chrome://flags`. Turn on `#prompt-api-for-gemini-nano-multimodal-input` and, if you see it, `#prompt-api-for-gemini-nano`. Restart Chrome. Make sure you have enough free space for the model.
2. Open the [live app with the AI log turned on](https://homeward-6999c.web.app/live/?showAi). Enter a name and the test number +1 212 555 0100, then allow location. You don't need to copy or share the link.
3. Go to **More → AI in Beacon** and download the model if asked. Wait until it says the model is ready. If the screen doesn't update, close it and open it again.
4. Keep Beacon open, turn off Wi-Fi and ask, "What should I do if someone follows me?"
5. Open **AI in Beacon** again. The new answer should say **On this computer**.

To use your own Firebase project in Chrome, follow the [Chrome steps](https://github.com/DavidFrumgarzts/beacon#4-chrome).

**Build for Android:** follow the [Android steps](https://github.com/DavidFrumgarzts/beacon#3-android) to use your own Firebase project. Debug builds use Logcat to show where AI answers ran.
