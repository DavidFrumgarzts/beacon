// "AI in Beacon": where Beacon's AI runs and why, and the last answers on this device with where each
// one really ran (what Firebase AI Logic reported). Nothing here leaves the device; no question or answer is kept.
import { FEATURES, PREFER_ON_DEVICE, ONLY_ON_DEVICE, aiLog, deviceModelState, sourceLabel, warmUp } from "../../js/ai.js";
import { esc, aiBadge } from "../../js/html.js";

const MODE = { [PREFER_ON_DEVICE]: "This computer first, the cloud if it can't", [ONLY_ON_DEVICE]: "This computer only" };
const modeText = (mode) => MODE[mode] || "Cloud only";
const STATE = {
  available: "Chrome's built-in model is ready on this computer. Answers work with no signal.",
  downloadable: "This Chrome can run a model on this computer, but hasn't downloaded it yet.",
  downloading: "Chrome is downloading its model. Until it's done, answers come from the cloud.",
  unavailable: "This browser has no built-in model, so answers come from the cloud. Private features use Beacon's plain rules instead.",
};
const when = (t) => new Date(t).toLocaleString([], { month: "short", day: "numeric", hour: "2-digit", minute: "2-digit" });

export async function aiScreen(app, { back, backIcon }) {
  const $ = (q) => app.querySelector(q);
  let progress = null, open = true;
  const draw = async () => {
    const state = await deviceModelState(), log = aiLog();
    app.innerHTML = `<div class="screen">
      <div class="title-row"><button class="back-inline" id="back" aria-label="Back">${backIcon}</button><h1>AI in Beacon</h1></div>
      <div class="card col"><div class="row-head"><div class="tile" style="background:var(--amber-tint);color:var(--amber)"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="5" width="18" height="12" rx="2"/><path d="M8 20h8"/></svg></div><div><div class="label">On this computer</div><p class="small">${STATE[state] || STATE.unavailable}</p></div></div>
        ${progress != null && state !== "available" ? `<p class="small" role="status">Downloading · ${Math.round(progress * 100)}%</p>` : state === "downloadable" ? '<button class="btn quiet" id="get">Download the model</button>' : ""}</div>
      <div class="card col"><h2>Last answers</h2>
        ${log.length ? `<div class="rows">${log.map((a) => `<div class="row-between"><div><div class="label">${esc(FEATURES[a.feature]?.name || "AI answer")}</div><p class="small">${esc(when(a.at))}</p></div>${aiBadge(sourceLabel(a.source))}</div>`).join("")}</div>` : '<p class="small">No AI answers on this device yet. Ask Beacon something first.</p>'}
        <p class="small">Kept on this device only. Questions and answers are not stored here.</p></div>
      <div class="card col"><h2>How each feature decides</h2><p class="small">With a connection, Ask Beacon first asks Gemini with Google Search through Beacon's server, so answers can use today's information. With no signal, or if that doesn't answer, the rule below applies.</p>
        ${Object.values(FEATURES).map((f) => `<div><div class="label">${esc(f.name)}</div><p class="small" style="color:var(--ink)">${esc(modeText(f.mode))}</p><p class="small">${esc(f.why)}</p></div>`).join("")}</div>
      <div class="grow"></div></div>`;
    $("#back").onclick = () => { open = false; back(); };
    $("#get")?.addEventListener("click", () => { progress = 0; draw(); warmUp((p) => { progress = p; if (open) draw(); }, true); });
  };
  await draw();
}
