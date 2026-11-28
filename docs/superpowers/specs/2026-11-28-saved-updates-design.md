# Saved, locked updates for trusted people (design)

Agreed with David on 2026-11-28 ("1, locked updates"; "work on it until it's ready to use", so the how is my call: the key in the link).

## Why

Today Mom gets an answer to "How is Julia?" only if Julia's phone is online with Beacon open at that moment. David wants the latest update kept on Beacon's servers so Mom always gets the last one, and nothing is lost when Julia goes offline, while keeping the promise "Nothing readable is kept on Beacon's servers".

## What it does

- While Beacon is open and online (web app: only while open; the browser stops location when closed), Julia's phone saves a locked update about every 5 minutes, and when she has moved: where she is (street and city), how far she walked in the last hour, her way back if she planned one, whether she's in an area to avoid, her last position, and her last hour's trail. With no signal, Firestore keeps the write on the phone and sends it when signal is back. Only the newest update is kept (one document, overwritten).
- The update is locked (AES-GCM 256, WebCrypto) with a secret key that lives only in the family link, after `#` (`/f/{shareId}#k=…`). The part after `#` is never sent to any server. Beacon's server stores only the locked text and the time it was saved.
- The family page opens it with the key from its link (and keeps the key in that browser, so it still works when opened later without the `#` part, e.g. from the Home Screen). It shows "Last update 23:41 (18 min ago)" with the text and a map link, above "Ask how Julia is" (the live answer still works as before).
- Links sent before this have no key: the page says "Ask {name} to send the link again to see saved updates". Julia's phone makes a key for an existing trip the first time it needs one, so the next link she sends has it.
- The text is Beacon's plain template (`answerText`), not AI: updates go every few minutes, and her location stays off the cloud AI.

## Approaches

1. **Chosen: one secret key in the family link.** One locked copy per update; works for anyone with the link, on any device, even before they first open it. Old links need resending; anyone with the link can read (as with the link today).
2. A key per trusted person, registered when they open the link. Separate access per person, but updates only for people who already opened the link, in that browser; more uploads and code.
3. Readable updates on the server (David chose locked).

## Server

- `trips/{tripId}/latest/now`: `{ lock: { iv, data }, savedAtMillis }`. The trip owner writes it (only those two fields, lock under 20 KB); the owner and live viewers (`canView`) read it; nobody else.

## Not in this step

- WhatsApp messages (next step, needs David's Meta developer account).
- Background updates while Beacon is closed (web can't; the Android app could).
