// Two things a phone browser needs that a desktop doesn't (used by Beacon live and the family page):
// 1. Tint: a screen with its own background color (an onboarding picture screen, the family page's top)
//    colors the whole page, including the strips beside the notch and under the home bar, and the browser's
//    own bar (theme-color), so the color never stops short.
// 2. Keyboard: on an iPhone the keyboard slides over the page instead of shrinking it. The page gets that
//    much room at the bottom (--kb, used by #app in styles.css) and the field being typed in scrolls into view.
const PLAIN = "#F7F4EE";

export function phoneFit(app, tintOf) {
  const meta = document.querySelector('meta[name="theme-color"]');
  let last = null;
  const paint = () => {
    const tint = tintOf(app) || null;
    if (tint === last) return;
    last = tint;
    document.documentElement.style.background = document.body.style.background = tint || "";
    app.style.background = tint || "";
    meta?.setAttribute("content", tint || PLAIN);
  };
  // The app swaps whole screens (childList); a tinted screen may also change its own color while she swipes.
  let inner = null, watched = null;
  new MutationObserver(() => {
    const el = app.firstElementChild;
    if (el !== watched) { inner?.disconnect(); watched = el; if (el) { inner = new MutationObserver(paint); inner.observe(el, { attributes: true, attributeFilter: ["style", "hidden", "class"], subtree: true }); } }
    paint();
  }).observe(app, { childList: true });
  paint();

  const vv = window.visualViewport;
  const typing = () => { const el = document.activeElement; return el?.matches?.("input:not([type=checkbox]), textarea") ? el : null; };
  const show = () => typing()?.scrollIntoView({ block: "center", behavior: "smooth" });
  if (vv) vv.addEventListener("resize", () => {
    const kb = Math.max(0, Math.round(window.innerHeight - vv.height - vv.offsetTop));
    document.documentElement.style.setProperty("--kb", `${kb > 80 ? kb : 0}px`);
    if (kb > 80) requestAnimationFrame(show);
  });
  document.addEventListener("focusin", () => setTimeout(show, 350)); // after the keyboard has finished sliding up
}
