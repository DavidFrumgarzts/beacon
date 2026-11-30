# Beacon

## Inspiration

After the army, our teammate David's sister traveled through India with no plan, no local numbers and often no signal. Nothing happened, but if it had, she couldn't have reached anyone, and her family wouldn't have known what to do. We kept talking about one scenario: you're in a taxi, the driver won't stop, and you have no signal. You'd need to find the emergency number, work out where to go, ask for help in another language and explain it all to your family, and [research on acute stress](https://pubmed.ncbi.nlm.nih.gov/27371161/) shows that stress impairs working memory. So we built Beacon to do that work for her, using cloud AI to prepare while she's online and on-device AI to help when she isn't.

## What it does

Before a trip, Beacon researches the city and saves its scams, areas to avoid, emergency numbers and places to get help. It reads her hotel booking and checks how far the hotel is from a hospital. While she's out, she can ask Beacon questions, plan a walk around areas to avoid and check whether something looks like a scam. If she's in danger, she holds SOS and types a few words, such as "taxi wont stop". Beacon turns them into a message for her family, steps for her to follow and a phrase to show someone nearby. At home, her family can follow the SOS in a browser or ask "How is she?" and get an answer written on her own device.

![Beacon researches a city online, saves what it finds and uses it to help when there's no signal](devpost/1-hybrid-over-time.png)

*Blue is cloud AI, amber is what Beacon saves, and green is on-device AI.*

| Feature | What it does | Google technology behind it |
|---|---|---|
| **Ask Beacon** | Answers safety questions using saved city facts, even offline | Firebase AI Logic hybrid inference, Gemini Nano, Gemini 3.5 Flash-Lite. Live questions can use Gemini 3.8 Flash with Google Search |
| **SOS** | Turns a few words into a family message, steps and a local phrase | Firebase AI Logic hybrid inference, Firestore, Cloud Messaging |
| **City research** | Finds areas to avoid and common scams, then saves them | Firebase AI Logic, Gemini, Google Search, Cloud Functions, Firestore |
| **Scam check** | Checks a photo, or compares a description with saved scams | Firebase AI Logic with image input |
| **Hotel check** | Finds a booking, reads it and measures the trip to a hospital | Gmail API, Google Identity Services, on-device structured output |
| **Safe Walk** | Plans a walk around areas to avoid when possible and explains the route | Firebase AI Logic on-device inference |
| **"How is she?"** | Lets her device answer her family, then encrypts the answer | Firebase AI Logic on-device inference, Firestore |
| **Family view** | Shows the SOS on a live map with a short summary and what to do next | Gemini Nano, Firestore, Cloud Messaging, Hosting |

Beacon runs on iPhone, web and Android. The iPhone app has the most features.

## How we built it

**Hybrid inference**

Every AI job has its own Firebase AI Logic mode: `PREFER_ON_DEVICE`, `ONLY_ON_DEVICE` or `ONLY_IN_CLOUD`. The on-device model is Gemini Nano or Apple Foundation Models, and the cloud model is `gemini-3.5-flash-lite`. If neither can answer, Beacon uses saved facts or a template, so no feature depends on a model being available.

**City research**

A Cloud Function (`researchAreas`) asks Gemini 3.8 Flash to search Google, including in the local language. Gemini 3.5 Flash-Lite turns that report into a list, code checks the sources, and OpenStreetMap supplies each area's shape. Firestore shares the result for up to 14 days, so the next traveler going there doesn't need a new search. Firebase AI Logic finds the city's scams separately.

**Ask Beacon**

On-device models are small and can't search the web, so we put the facts in the prompt. They include emergency numbers, the five nearest open places, areas to avoid with their hours, six local phrases and the last two exchanges. The model must copy numbers and names exactly and answer in three steps or fewer. A separate Cloud Function (`askBeacon`) uses Google Search for live questions.

**SOS**

A plain message is ready before any model runs, and she can send it at any time. When she pauses, hybrid AI rewrites her note in one or two sentences without adding facts. Code adds the time, location, police number and family link, then chooses the steps, phrase and nearest open place. Firestore queues updates while she's offline and syncs them when she reconnects.

![A short SOS note becomes a message for family, steps for the traveler and a phrase for someone nearby](devpost/2-sos-three-outputs.png)

*Our Rio demo. One note becomes a message for her family, steps for her and a phrase in Portuguese.*

**Safe Walk**

Beacon builds its own walking graph from OpenStreetMap and finds a route with Dijkstra's algorithm. Main and lit streets cost less, unlit streets cost 1.5 times more, and each meter inside an area to avoid costs 25 times more. On-device AI turns the list of streets into one or two sentences, and Beacon rejects anything over 280 characters.

**Hotel check**

The Gmail API finds booking emails with read-only access, or she can paste one in. An on-device model returns six fields: hotel, address, city, country, check-in and check-out. If the model isn't ready, Beacon uses a plain text parser instead of sending the booking to a cloud model.

**"How is she?"**

A family member's browser creates a P-256 key pair and sends its public key with the question through Firestore. Her open, connected device writes the answer on-device, locks it with ECDH and AES-256-GCM, and sends it back. Only that browser can open it. Each browser can get a new location at most once every five minutes, and she can pause answers at any time.

![The family's question goes to her device, which writes the answer, encrypts it and sends it back](devpost/3-how-is-she.png)

*The server passes along the question and the locked answer. It can't read the answer.*

**Backend**

Anonymous Firebase Authentication means there's no account to create. Firestore Security Rules control who can read and write each trip, App Check protects AI Logic and our functions, and Secret Manager stores the Gemini key. Hybrid AI has its own Firebase project, separate from family data.

![Beacon's apps, the Firebase AI project and the main Firebase project](devpost/4-architecture.png)

*System architecture.*

---

# Judging Notes

## 🧠 Technological Implementation

Beacon doesn't have one AI setting for the whole app. We chose a Firebase AI Logic mode for each job based on two questions: does it have to work offline, and is the data too private for a cloud model?

![Beacon's AI jobs grouped into three modes: device first, device only and cloud only](devpost/0-iphone-night.png)

*Each job's AI mode. If no model can answer, Beacon uses saved facts, rules or a template.*

THREE MODES

| AI job | Mode | Why | If no model can answer |
|---|---|---|---|
| **Ask Beacon** | Device first, then cloud | Has to work with no signal | Saved facts |
| **SOS message** | Device first, then cloud | Seconds matter, and she may be offline | The plain message |
| **Scam photo** | Device first when the SDK can give the model photos, otherwise cloud | Works offline on supported devices | She describes it, and rules check it |
| **"How is she?"** | Device only | Uses her location | A plain answer from the same facts |
| **Booking reader** | Device only | Reads her email | A text parser |
| **Safe Walk note** | Device only | Describes where she's walking | The list of streets |
| **Family SOS summary** | Device only | Uses her SOS details | A pre-written summary |
| **City scams** | Cloud only, then saved | Needs a larger model's knowledge | Scams she already saved |

PRIVATE BY DEFAULT

- **Safe default.** In the iPhone and web mode maps, any feature without a mode becomes `ONLY_ON_DEVICE`. Forgetting to choose one can't send its data to a cloud model.
- **No waiting on a download.** `ONLY_ON_DEVICE` can wait while Chrome downloads its model. We check `LanguageModel.availability()` first, and if the model isn't ready, the backup answers right away.
- **Private backups.** When a device-only job fails, Beacon uses a template, a parser or saved facts. It never retries with a cloud model.

STRUCTURED OUTPUT ON BOTH SIDES

- **One booking format.** On the web, the same JSON schema is passed as `responseConstraint` on the device and `responseJsonSchema` in the cloud. On iPhone, a `@Generable` type does the same job.
- **Only the sample can use the cloud.** Our sample booking is made up, so it runs device first. Real bookings are device only.

SHOWING WHERE AI RAN

- **From the response.** The **On device** or **Cloud** label on a hybrid answer comes from the SDK's response (`inferenceSource` or `modelVersion`), not from the mode we asked for.
- **AI in Beacon.** This screen shows each job's mode, the reason for it and where the last 20 logged results came from. It doesn't save questions or answers.

CHECKS ON THE OUTPUT

- **Facts come from code.** The SOS model only rewrites her note. Code adds the emergency number and location.
- **Family summary.** Beacon rejects an AI summary that names a listed crime she didn't mention, or includes a phone number that isn't in the facts. Her family sees the pre-written version instead.
- **Area sources.** An area found with Search needs a page linked to a sentence that names it, and the full report needs at least two sites. We drop outlines larger than 6 km² and descriptions that use words about who lives there, such as ethnicity, religion or poverty.

TESTING

- **On-device AI.** In Chrome, Ask Beacon, the booking reader and a sign photo all ran on-device with Gemini Nano. In the iPhone simulator, the SDK reported that Apple's on-device model answered Ask Beacon. We haven't tested it on a physical phone yet.
- **Automated tests.** All 495 tests across web, Android and Cloud Functions passed on November 30.

## 💡 Quality of the Idea

Hybrid AI is often used as a backup: if one model isn't available, use the other. Beacon also uses the two at different times. The cloud does research while she has a connection, and the device can use the results after she loses it.

THE CLOUD PREPARES, THE DEVICE HELPS

- **Offline answers from live research.** Google Search can't run offline, so Beacon searches ahead of time and saves the areas it finds. Later, the on-device model can use them to answer questions with no signal.
- **Her hotel's city is ready too.** After she saves a real booking, Beacon can research areas to avoid in that city before she arrives. The research gets the city and country, not the booking.

HER DEVICE ANSWERS FOR HER

- **Less to do.** When her family asks "How is she?", she doesn't have to stop and type a reply. Her device can write the answer from her latest location and recent walk.
- **If her device can't be reached.** It also saves an encrypted update about every five minutes while Beacon is open and online. Her family can open the latest one if her device can't answer.

AI ON THE FAMILY'S SIDE

- **The browser writes the summary.** During an SOS, Gemini Nano can turn the updates into a short summary in her family's own browser, without sending them to a cloud model.

## 🎨 Design

Every screen had to pass one test: does it leave a frightened person with fewer decisions? During an SOS, AI handles the wording so she can focus on getting help.

ONE NOTE, THREE KINDS OF HELP

- **For her family.** A clear message with the time, her location when available, and what to do next.
- **For her.** A call button, the nearest open place to get help and three short steps. Being followed and being in a taxi that won't stop have different steps.
- **For someone nearby.** A large phrase in the local language when one is saved, so she doesn't have to translate it herself.

NOTHING WAITS FOR AI

- **Ready to send.** The plain SOS message comes first. AI can improve it, but the Send button never waits.
- **Queued isn't sent.** SOS shows "Not sent yet" and how many saved location points are waiting for a signal, so she doesn't think her family knows before they do.

QUICK TO REACH

- **Outside the app.** SOS and Safe Walk appear as Live Activities on the Lock Screen and in the Dynamic Island. Widgets, a Control Center button and shortcuts open Beacon quickly. Opening SOS never sends it.
- **No app for family.** A private link opens the map, updates and next steps in any modern browser.

WHAT THE DEMO SHOWS

**[UPDATE AFTER FILMING]**

1. With a connection, Beacon researches a city and saves the results.
2. The connection is turned off. Ask Beacon answers, and the label says it ran on the device.
3. A few words in SOS become a message, steps and a local phrase.
4. The connection comes back, and the SOS appears on the family's map.
5. The family asks "How is she?", and her device answers.

## 🌍 Potential Impact

Beacon is for people in unfamiliar places, especially when they're alone, out at night or without a signal. It's also for the people at home who can see a dot on a map but don't know what's happening.

THE NEED

- **One country, one year.** The UK Foreign Office gave serious consular help to [17,058 people](https://www.gov.uk/government/news/17000-british-nationals-abroad-supported-by-foreign-office-last-year) between April 2014 and March 2015. Their problems varied, but many travelers need help far from home.

HOW IT SCALES

- **New cities.** Beacon researches a city when a traveler needs it, so we don't have to write a guide for each one. Firestore then shares areas found by `researchAreas` with other travelers.
- **Limits on searches.** `researchAreas` can start research with Google Search for up to 20 cities a day. `askBeacon` allows 30 tries per person and 100 in total. After that, Ask Beacon goes back to hybrid inference.

WHAT BEACON CAN'T DO

- **Safety.** An unmarked street isn't always safe. AI can make mistakes, and scams from a model's general knowledge may not have been checked. Emergency numbers can also be wrong near a border, or if her location or saved information is out of date. Check numbers before a trip.
- **Connection.** SOS updates need a connection to reach her family. Texts need a cell signal. Automatic family alerts need Beacon to be open and connected.
- **Privacy.** "Device only" describes where AI runs. If Ask Beacon, an SOS message or a photo check uses the cloud, it sends what's needed for the answer. That can include recent chat, nearby places, her name or the photo. On the Gemini Developer API's free tier, Google may use what's sent to improve its products. Maps and address searches also use online services. Live SOS updates aren't end-to-end encrypted, and anyone with the full family link can open saved updates.

## 🔧 Google APIs

Firebase AI Logic runs our hybrid inference. Other Google tools find information, save it and get it to her family.

WHAT EACH ONE DOES

| Google technology | What Beacon uses it for |
|---|---|
| **Firebase AI Logic** | Hybrid, device-only and cloud-only inference, image input and structured output |
| **Gemini Nano** | On-device answers, photo checks and structured output in Chrome, plus on-device AI on supported Android phones |
| **Gemini 3.5 Flash-Lite** | The cloud side of hybrid inference, city scams and turning research into a list |
| **Gemini 3.8 Flash + Google Search** | City research and live Ask Beacon answers |
| **Agent Platform + Google Search** | Android city packs, through Firebase AI Logic |
| **Cloud Functions** | City research, live answers and family alerts |
| **Cloud Firestore** | Offline updates, family data, locked answers and shared city research |
| **Firebase Authentication** | Anonymous sign-in, with no account to create |
| **Firestore Security Rules** | Control who can read and write each trip |
| **App Check + reCAPTCHA Enterprise** | Help block requests that don't come from our apps |
| **Cloud Messaging** | Sends browser alerts to family |
| **Remote Config** | Can change the web app's cloud model without a new release |
| **Secret Manager** | Keeps the Gemini server key out of our apps and repo |
| **Firebase Hosting** | Hosts the web app and family page |
| **Gmail API + Google Identity Services** | Find booking emails with read-only access (approved test accounts for now) |
| **Google Maps links** | Open shared locations and driving directions |
| **Google Fonts** | Fonts for the web app |

WORKAROUNDS

| What got in the way | What we built |
|---|---|
| **Google Search can't run offline.** | Beacon searches ahead of time and saves the areas it finds for on-device AI to use later. |
| **Gemini often answered from memory when we asked it for JSON.** | We split the job in two. Gemini 3.8 Flash searches to answer a plain question, we check that it used real web pages, and Flash-Lite makes the list. |
| **Our hybrid AI project returned a 429 error for Google Search.** | Hybrid AI stayed in its own project. Search runs separately, with daily limits on our Cloud Functions. |
| **The iPhone SDK doesn't have `InferenceMode`.** | We made the same three choices using the SDK's `hybridModel`, `systemModel` and `geminiModel`. |
| **The iPhone SDK can't give photos to Apple's on-device model.** | Cloud AI checks the photo. Offline, she can describe what she sees, and rules compare it with saved scams. |
| **Google Routes' terms didn't fit an offline map.** On November 25, they didn't allow us to save directions or show routes on another company's map. | We built our own OpenStreetMap router that avoids these areas when possible, and kept Google Maps links for locations and driving. |
| **On-device AI can't run in the background.** | Beacon saves encrypted updates while it's open. Safety alerts use code, so they don't need a model. |
| **Gmail is online, but booking emails are private.** | Gmail finds the email, but only on-device AI can read a real booking. |

---

## Challenges we ran into

The hardest part was getting Gemini to search. When we asked for dangerous areas as JSON, it often skipped Google Search and answered from memory, and the list still looked believable. We split the work into two calls: Gemini 3.8 Flash searches to answer a plain question, then Flash-Lite makes the list. Between them, code rejects any report with no web pages. Afterward, it uses Google's grounding data to match each area to a page. Hybrid inference also works differently across SDKs. Some use modes, others use separate model types, and photo support varies. We gave each AI job a mode and reason in one shared plan, then wrote down where a platform had to differ. Device-only jobs needed private backups too, so each has a template, parser or set of saved facts instead of switching to the cloud.

## Accomplishments that we're proud of

We're proudest that hybrid AI shaped how Beacon works, instead of being added at the end. It decides what Beacon prepares online, what can still help offline and which data never goes to a cloud model. We built eight AI jobs across three modes, and each has a plan for when no model can answer. A few words can become a family message, steps and a phrase for someone nearby. A family can also get an answer from her device that our server can't read. We built all of this for iPhone, web and Android during the hackathon.

## What we learned

We learned to ask what the cloud should do before she loses signal, not just whether a job should use the cloud or the device. That's why Beacon researches early and saves the facts it will need. We also learned that a small model can do more with the right facts, so we spent more time choosing them than writing long instructions. In an emergency, AI is most useful when its job is small. It can turn a rushed note into a clear sentence, but it shouldn't be guessing a phone number.

## What's next for Beacon

First, we'll test every on-device mode on physical phones in airplane mode, measuring speed and reliability. Then we'll test with travelers and their families to see how quickly people get help and whether they understand each alert's status. We also want travel safety experts to review the steps, phrases and areas to avoid. Finally, we'll bring every feature to every platform, with on-device photo checks wherever the SDK supports them. **[ADD A REAL TESTER QUOTE WITH PERMISSION, OR DELETE THIS NOTE.]**

## What we built during the hackathon

Beacon is a new project, and its first commit was on November 24, 2026. During the hackathon, we built all three apps, the family page, the backend and the hybrid AI features. We used open-source libraries, OpenStreetMap and other public data, and AI coding tools including Claude Code. **[TEAM: confirm that no earlier code or assets were reused. If any were, list them here.]**

Team: David Frumgarzts, Alwis Lim and Julia.

## Built with

firebase-ai-logic, gemini, gemini-nano, google-search, firebase, cloud-firestore, cloud-functions, firebase-authentication, firebase-cloud-messaging, firebase-app-check, firebase-remote-config, firebase-hosting, recaptcha-enterprise, secret-manager, gmail-api, google-identity-services, apple-foundation-models, swift, swiftui, activitykit, widgetkit, mapkit, kotlin, jetpack-compose, javascript, leaflet, openstreetmap

## Try it out

- **Live app:** https://homeward-6999c.web.app
- **Code:** https://github.com/DavidFrumgarzts/beacon
- **Video:** **[ADD THE PUBLIC YOUTUBE LINK, 3 MINUTES OR LESS]**

**Test hybrid AI in Chrome (nothing to build)**

1. In desktop Chrome 139 or later, open `chrome://flags`. Turn on `#prompt-api-for-gemini-nano` and `#prompt-api-for-gemini-nano-multimodal-input`, then restart Chrome. The model needs about 22 GB of free space.
2. Open the [live app](https://homeward-6999c.web.app). Enter a name and the test number +1 212 555 0100, then allow location. Don't tap **Text them the link**.
3. Go to **More → AI in Beacon** and download the model if asked. Wait until it says the model is ready. If the screen doesn't update, close it and open it again.
4. Keep Beacon open, turn off Wi-Fi and ask, "What should I do if someone follows me?" The label should say **On this computer**.
5. Turn Wi-Fi back on. To try the photo check, finish setup at [`/rio`](https://homeward-6999c.web.app/rio) and open **Scan**. To watch a made-up SOS on the family page, open [`/demo`](https://homeward-6999c.web.app/demo).

**Build the apps:** follow the [iPhone guide](https://github.com/DavidFrumgarzts/beacon/blob/main/ios/README.md) or the [Android steps](https://github.com/DavidFrumgarzts/beacon#android). To test hybrid AI on iPhone, you need your own `BeaconAI-Info.plist`, a registered App Check debug token and, for on-device answers, Apple Intelligence.
