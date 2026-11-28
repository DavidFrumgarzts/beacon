# Saved Locked Updates Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Julia's phone saves a locked latest update every few minutes; the family page opens it with the key in its link.

**Architecture:** A symmetric key (base64url, 32 bytes) is made once per trip on her phone and added to the family link after `#k=`. `web/live/js/answering.js` locks and writes `trips/{tripId}/latest/now`; `web/js/familyask.js` reads and opens it; `web/js/family.js` draws it.

**Tech Stack:** WebCrypto AES-GCM, Firestore (modular SDK via `web/js/firebase.js`), vitest, Firebase rules emulator.

**Spec:** `docs/superpowers/specs/2026-11-28-saved-updates-design.md`

## Global Constraints

- The key never leaves the browser except inside the link's `#` part; never in a Firestore document, a query string or a log.
- `latest/now` fields: exactly `lock` (map with `iv`, `data`) and `savedAtMillis` (number).
- No AI for saved updates: `answerText` only.
- Every file in `web/js` listed in `web/sw.js`; bump `web/live/sw.js` cache.

## Review Focus

- An old link (no `#k=`): page says to ask for the link again, no error.
- A wrong or damaged key: no crash; same message.
- Her phone offline: the write is queued, not lost (Firestore persistence), and no error shows to her.
- The page opened later without `#` (Home Screen): key from this browser's storage.
- Rules: a stranger with the share id but no viewer doc can't read `latest`; a viewer can't write it.

---

### Task 1: Link key and lock (`web/js/seal.js`, `web/js/incident.js`)
- [ ] Tests in `web/tests/seal.test.js`: `makeLinkKey()` is 43 base64url chars; `lockWith(k, text)` → `{iv, data}`; `openWith(k, lock)` returns text; `openWith(otherKey, lock)` throws; `linkKeyFrom("#k=abc")` → "abc", `linkKeyFrom("")` → null.
- [ ] `familyLink(shareId, at, key)` appends `#k=${key}` when key is given (test in existing incident tests).

### Task 2: Rules (`backend/firebase/firestore.rules`, `backend/firebase/tests/rules.test.js`)
- [ ] Tests: owner writes `latest/now`; viewer with live share reads; stranger can't read; viewer can't write; extra field refused.

### Task 3: Her phone saves (`web/live/js/answering.js`)
- [ ] `ensureLinkKey()` adds `linkKey` to `store.trip`; `checkinLink` and the SOS link use it.
- [ ] `startSaving(getCtx)`: every 5 min and on `recordTrail` writes, if the trip is created and online-or-not, lock `{text, at, trail, savedAt}` and `setDoc(latest/now)` without awaiting the server.

### Task 4: Family page shows it (`web/js/familyask.js`, `web/js/family.js`)
- [ ] `watchLatest(shareId, key, onUpdate)`; key from `location.hash`, kept per share in localStorage.
- [ ] Draw "Last update HH:MM (N min ago)" + text + map link; old-link note.

### Task 5: Verify and ship
- [ ] `cd web && npx vitest run`; `cd backend/firebase && npm test`; e2e; check in the browser with the emulators; commit, push, deploy hosting and rules.
