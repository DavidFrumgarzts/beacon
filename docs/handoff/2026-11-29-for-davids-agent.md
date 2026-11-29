# For David's agent: deploy the fixes and turn on cloud AI (2026-11-29)

Alwis merged PRs #14 and #15, then pushed commit `24921c4` (bug fixes) straight to `main`. Nothing in this
file changes code. These are the steps that need an account with access to the Firebase projects, which
Alwis's machine doesn't have: the Firebase CLI there isn't signed in. Do them in order and tick each one.

Rules that still hold: no new paid services, APIs, quotas or plans. Firebase on the team's billing account is
fine, used the way the code already uses it. Don't paste tokens or keys into this repo, a PR or an issue.

## 1. Deploy the `researchAreas` fix (main project `homeward-6999c`)

What `24921c4` changed in `backend/functions/index.js`:
- The city is looked up on OpenStreetMap **before** a Google Search slot is spent. A made-up name returns
  `partial: true` and costs nothing.
- `gemini()` gives up after 30 s instead of waiting forever.
- Shaping areas on Nominatim stops at 150 s, so the result is saved before the 180 s function timeout.
- Answers without Google Search (the daily cap of 20 was reached, or the search failed) come back with
  `partial: true`. The phone (`web/live/js/areasearch.js`) asks again in an hour instead of keeping them for 14 days.

Steps:
- [ ] `firebase login` with an account that can deploy to `homeward-6999c`.
- [ ] From the repo root: `cd backend/functions && npm ci && npm test`. Expect 23 passing.
- [ ] From the repo root: `firebase deploy --only functions:researchAreas --project homeward-6999c`.
      Deploy only this one function. Hosting and the other functions don't need it.
- [ ] Check the model names used by the function: `gemini-3.5-flash-lite` (`MODEL`) and `gemini-3.8-flash`
      (`SEARCH_MODEL`). Run `firebase functions:log --only researchAreas --project homeward-6999c` after one real call.
      `search failed 404` or `The AI didn't answer` means a name is wrong. Fix it in `index.js`, run
      the tests, deploy again, and open a PR with the change.
- [ ] Confirm that the `GEMINI_KEY` secret exists and belongs to a key **with no billing**:
      `firebase functions:secrets:access GEMINI_KEY --project homeward-6999c` (only check that it prints something; don't copy it anywhere).

## 2. Turn on cloud AI on localhost (App Check debug tokens)

Today every local run shows the "No AI" fallback. A browser check on `http://localhost:4173/live/` showed:
- `403` on `content-firebaseappcheck.googleapis.com/.../homeward-6999c/...:exchangeDebugToken`, because the debug token isn't registered;
- `401` on `firebasevertexai.googleapis.com/.../projects/beacon-ai-0c8389/...:generateContent`;
- `401` on `us-central1-homeward-6999c.cloudfunctions.net/researchAreas`.

All three come from the same cause: App Check is enforced and no debug token is registered. The web code
(`web/js/firebase.js`, `web/js/ai.js`) uses **one** debug token for both projects, so register the same token in both.

- [ ] Make one debug token for the team (a UUID v4 works, e.g. `uuidgen | tr A-Z a-z`).
- [ ] Register it in **both** projects: Firebase console > App Check > Apps > the web app > ⋮ > Manage debug tokens:
  - main project `homeward-6999c`: the web app `1:13747981493:web:960675784c35d2b57342fc`;
  - AI project `beacon-ai-0c8389`: its web app, the one whose config is in `web/ai-config.js`.
- [ ] Send the token to Alwis **privately**, not in the repo. They add it to their git-ignored
      `web/firebase-config.js` as `appCheckDebugToken: "<token>"`.
- [ ] Check: open `http://localhost:4173/live/`, finish onboarding, and ask the AI something. The answer should come
      from the cloud model, not the plain-rules fallback, and the console should show no `403` on `exchangeDebugToken`.
- [ ] Phones (when built): each debug install prints its own token (Android in Logcat, iOS in the Xcode console).
      Register those in the AI project too, as described in README.md > "App Check (needed before any cloud AI call works)".

The hosted site (`homeward-6999c.web.app`) needs no debug token: it uses reCAPTCHA Enterprise with the
site keys in `web/appcheck-config.js` and `web/ai-config.js`. Those two files are now git-ignored, as
`ai-config.example.js` always said. They are still uploaded with the site because `firebase.json` doesn't ignore
them. Keep your local copies when you deploy hosting.

## 3. Optional: the browser end-to-end tests

`cd web && npm run test:e2e` needs **Java 21+**: firebase-tools no longer runs the emulators on Java 17.
Install a free JDK 21 (e.g. `brew install openjdk@21`) and run the tests. Expect `tests/e2e/smoke.spec.js` to pass.

## Not for you (yet)

- The iOS app has never been compiled: Alwis's Mac can't run Xcode 27, and Xcode 26.3 isn't installed.
- No other open PRs. Every remote branch is already merged into `main`.

## When you're done

Reply on this PR with what you did and anything that failed, for example a wrong model name or a missing secret.
