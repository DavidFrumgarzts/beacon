// A button that only fires after being held for `ms`, with a fill that grows while you hold, so it can't go
// off in a pocket (same as the iPhone and Android apps: 1.5 seconds). A short tap fires nothing: the label
// says "Keep holding" for a moment. Works with the keyboard too (hold Space or Enter).
export function holdButton(el, fire, ms = 1500) {
  const label = el.querySelector("span"), words = label.textContent;
  let timer = null, hint = null;
  const stop = (fired) => {
    if (!timer) return;
    clearTimeout(timer); timer = null;
    el.classList.remove("holding");
    if (fired === true) return;
    label.textContent = "Keep holding to send";
    clearTimeout(hint); hint = setTimeout(() => { label.textContent = words; }, 1500);
  };
  const start = () => {
    if (timer) return;
    clearTimeout(hint); label.textContent = words;
    el.style.setProperty("--hold", `${ms}ms`);
    el.classList.add("holding");
    timer = setTimeout(() => { stop(true); navigator.vibrate?.(200); fire(); }, ms);
  };
  el.addEventListener("pointerdown", (e) => { if (!e.button) start(); });
  for (const name of ["pointerup", "pointerleave", "pointercancel", "blur", "keyup"]) el.addEventListener(name, stop);
  el.addEventListener("keydown", (e) => { if ((e.key === " " || e.key === "Enter") && !e.repeat) start(); });
  el.addEventListener("contextmenu", (e) => e.preventDefault()); // a phone's long-press menu
  el.addEventListener("click", (e) => e.preventDefault());
}
