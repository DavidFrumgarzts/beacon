// The first four onboarding screens (Figma "Beacon onboarding (new look)", section "Onboarding v2, tinted"):
// a soft full-screen tint per screen, a big picture on top, a bold headline and one line under it, Skip or back
// at the bottom left and a square next button at the bottom right.
// She swipes (or taps next). While she does, the tint blends into the next one and each picture's three layers
// (things, other people, the traveler) slide at different speeds, so the scene feels alive.
// Pictures: img/intro/ (drawn for Beacon; transparent, 960 x 660, stacked exactly).
// Each screen shows what Beacon does and, where Beacon needs something for it, asks on that same screen:
// the first asks for her location, the last leads into adding her people. `ask` is the button's words.
const PAGES = [
  { art: "1-walk", layers: ["objects", "people", "traveler"], tint: "#E7EEFF", shape: "#C9D8FF", title: "Walk back<br>the safe way", ask: "Allow location", needs: "location",
    text: "Beacon marks the areas to avoid at night and walks you around them, on busy, lit streets.", alt: "A traveler walks along a lit street; a dotted route curves around a red area." },
  { art: "2-nosignal", layers: ["objects", "people", "traveler"], tint: "#FFEBDA", shape: "#FFD5AE", title: "Help that works<br>with no signal",
    text: "Police, hospitals and the way there are saved on your phone before you need them.", alt: "She checks her phone at a bus stop with no signal; a big phone shows the saved way to a hospital." },
  { art: "4-sos", layers: ["objects", "people", "traveler"], tint: "#FDE4E4", shape: "#F9C6C6", title: "One hold<br>sends your SOS",
    text: "Your location goes to the people you trust, and the police number is one tap away.", alt: "She holds up her phone beside a big SOS button; her people and an officer hurry to her." },
  { art: "3-people", layers: ["objects", "people"], tint: "#E4F4EC", shape: "#BFE6D2", title: "Your people can<br>check on you", ask: "Add your people", needs: "people",
    text: "They ask how you are. Beacon answers for you with where you are, even when you can't.", alt: "Her parents at home look at a phone together." },
];
const SPEED = { objects: 0, people: 0.22, traveler: 0.42 }; // extra slide per layer, as a share of the screen's width
const rgb = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
const mix = (a, b, t) => `rgb(${rgb(a).map((v, i) => Math.round(v + (rgb(b)[i] - v) * t)).join(",")})`;
const chevron = (d) => `<svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${d}"/></svg>`;

// Draws the intro into `app`. done() runs after the last screen; skip() when she taps Skip.
// allowLocation() asks the browser for her location and resolves to "" or a short note to show (e.g. when it is off).
export function intro(app, { done, skip, allowLocation }) {
  app.innerHTML = `<div class="intro" style="background:${PAGES[0].tint}">
    <div class="intro-track" id="track" tabindex="0" aria-label="What Beacon does, 4 screens">
      ${PAGES.map((p, i) => `<section class="intro-page" style="--shape:${p.shape}" aria-label="${i + 1} of ${PAGES.length}">
        <div class="intro-art" role="img" aria-label="${p.alt}">
          <i class="intro-shape tri"></i><i class="intro-shape arc"></i><i class="intro-shape blob"></i><i class="intro-dot a"></i><i class="intro-dot b"></i><i class="intro-dot c"></i>
          ${p.layers.map((l) => `<img class="intro-layer" data-layer="${l}" src="img/intro/${p.art}-${l}.webp" alt="" draggable="false">`).join("")}
        </div>
        <div class="intro-text"><h1>${p.title}</h1><p class="intro-note" role="status"></p></div>
      </section>`).join("")}
    </div>
    <div class="intro-foot"><button class="intro-left" id="left">Skip</button><button class="intro-next" id="next" aria-label="Next"><span></span>${chevron("m9 5 7 7-7 7")}</button></div>
  </div>`;
  const root = app.querySelector(".intro"), track = app.querySelector("#track"), left = app.querySelector("#left"), nextBtn = app.querySelector("#next"), pages = [...app.querySelectorAll(".intro-page")];
  const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const page = () => Math.max(0, Math.min(PAGES.length - 1, Math.round(track.scrollLeft / (track.clientWidth || 1)))); // no width yet: the first screen
  const to = (i) => track.scrollTo({ left: i * track.clientWidth, behavior: still ? "auto" : "smooth" });
  let shown = -1;
  const paint = () => {
    const w = track.clientWidth || 1, x = track.scrollLeft / w, i = Math.max(0, Math.min(PAGES.length - 1, Math.floor(x))), t = Math.min(1, Math.max(0, x - i));
    root.style.background = mix(PAGES[i].tint, PAGES[Math.min(PAGES.length - 1, i + 1)].tint, t);
    if (!still) pages.forEach((el, n) => { const off = n - x; el.querySelectorAll(".intro-layer").forEach((img) => { img.style.transform = `translateX(${(off * SPEED[img.dataset.layer] * w).toFixed(1)}px)`; }); });
    const now = page();
    if (now !== shown) { shown = now; left.innerHTML = now ? chevron("m15 5-7 7 7 7") : "Skip"; left.setAttribute("aria-label", now ? "Back" : "Skip");
      const ask = PAGES[now].ask || ""; nextBtn.classList.toggle("wide", !!ask); nextBtn.firstElementChild.textContent = ask; nextBtn.setAttribute("aria-label", ask || "Next"); }
    pages.forEach((el, n) => { if (Math.abs(n - x) < 1) el.classList.add("on"); }); // a screen's picture fades in once, as it first comes into view
  };
  track.addEventListener("scroll", () => requestAnimationFrame(paint), { passive: true });
  addEventListener("resize", paint);
  left.onclick = () => (page() ? to(page() - 1) : skip());
  const forward = () => (page() >= PAGES.length - 1 ? done() : to(page() + 1));
  nextBtn.onclick = async () => {
    const i = page();
    if (PAGES[i].needs !== "location" || !allowLocation) return forward();
    nextBtn.disabled = true;
    const note = await allowLocation();
    nextBtn.disabled = false;
    if (!note) return forward();
    pages[i].querySelector(".intro-note").textContent = note; // location is off: say so, then go on
    setTimeout(() => { if (page() === i) forward(); }, 1800);
  };
  track.addEventListener("keydown", (e) => { if (e.key === "ArrowRight") to(Math.min(PAGES.length - 1, page() + 1)); if (e.key === "ArrowLeft") to(Math.max(0, page() - 1)); });
  paint();
}
