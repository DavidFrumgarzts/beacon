// The website's one way to show a description (the same as the iPhone app's WithDetails): the basics always, the
// description in place when she asks for it. One listener for the whole page opens and closes them all.
// - tapRow: true: tapping the row does nothing else, so the whole row opens it. The row is then inside a button:
//   only text and pictures (<span>, <svg>), never a button, link or field.
// - tapRow: false: the row already does something, so only the info button beside it opens the description.
// Never put in `details`: warnings about red areas, errors, SOS or alert status, emergency numbers, what people with
// her link can see, what a permission is for, or anything else she needs in an emergency.
import { esc } from "./html.js";

const ICON = '<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="10"/><path d="M12 11v6M12 7.200v.1"/></svg>';

// Read from the page itself, so a screen that is drawn again keeps what she opened.
export const isOpen = (id, page = globalThis.document) => page?.getElementById(id)?.hidden === false;

// id: unique on the page. about: for screen readers, "Scan" is read as "About Scan". row and details are HTML, with
// every value in them already escaped. No details: just the row, with no info button.
export function withDetails({ id, about, row, details, tapRow = false, open = isOpen(id) }) {
  if (!details) return row;
  const state = `type="button" aria-expanded="${!!open}" aria-controls="${esc(id)}"`, label = esc(`About ${about}`);
  return `<div class="details">${tapRow
    ? `<button class="details-row" ${state}><span class="details-main">${row}</span><span class="details-icon" role="img" aria-label="${label}">${ICON}</span></button>`
    : `<div class="details-head"><div class="details-main">${row}</div><button class="details-icon" ${state} aria-label="${label}">${ICON}</button></div>`
  }<div class="details-text" id="${esc(id)}"${open ? "" : " hidden"}>${details}</div></div>`;
}

export function toggleDetails(button, page = document) {
  const text = page.getElementById(button.getAttribute("aria-controls"));
  if (!text) return;
  text.hidden = !text.hidden;
  button.setAttribute("aria-expanded", String(!text.hidden));
}

// Draws a box again only when something in it changed, so a button she is on with the keyboard keeps its focus.
export function redrawBox(box, html) {
  if (box.drawnHtml === html) return false;
  const on = box.contains(document.activeElement) ? document.activeElement.getAttribute("aria-controls") : null;
  box.drawnHtml = html; box.innerHTML = html;
  if (on) [...box.querySelectorAll("[aria-controls]")].find((b) => b.getAttribute("aria-controls") === on)?.focus({ preventScroll: true });
  return true;
}

// Capture: it comes before a screen's own click handlers, which may draw the box again.
globalThis.document?.addEventListener("click", (e) => {
  const button = e.target.closest?.(".details-row, button.details-icon");
  if (button) toggleDetails(button);
}, true);
