// Overlays: start sheet, match arena, outcome, victory, recall, capture,
// forms, Weekly Checkup, and the story recaps.
import { html, raw, t, tObj, store, esc, $, $$, get, post, attempt, toast, chime, clock, hooks, matchElapsed, shortDate, weekdayName, reduceMotion, dayDiff, addDays, captureFields, restoreFields } from "./core.js";
import { icon, CHAMPION_ICONS } from "./icons.js";
import { crest, crestMask, marks, flame, dial, rays, DIAL, magicPalette, stageStates, stageIcon } from "./art.js";
import { ic, champById, activeChampions, champDot, actionRow } from "./components.js";
import { bars, mountCharts } from "./charts.js";
import { healthPanel, fmtHours } from "./views/schedule.js";
import { ghostOut, overlayIn } from "./feel.js";
import { morph } from "./morph.js";
import { emblem, monogram, roman, seen } from "./campaign.js";
import { applySeasonTheme } from "./theme.js";
import { emberGem } from "./gem.js";
import { projectArt } from "./projectart.js";

const STATE = { current: null };
const LIVE = new Set(["arena", "log"]);           // re-render when app state changes
export const COLORS = [
  ["#3987E5", "Lapis"], ["#D95926", "Copper"], ["#199E70", "Jade"], ["#C98500", "Saffron"],
  ["#D55181", "Rose"], ["#0CA30C", "Fern"], ["#9085E9", "Violet"], ["#E66767", "Coral"],
];

export function overlayOpen(type) { return type ? STATE.current?.type === type : !!STATE.current; }
export function currentOverlay() { return STATE.current; }

export function openOverlay(o) {
  STATE.current = o;
  renderOverlay(true);
  hooks.rail();
}
export function closeOverlay() {
  const was = STATE.current;
  STATE.current = null;
  const root = $("#overlay-root");
  ghostOut(root);
  if (root) root.innerHTML = "";
  if (was && was.returnFocus && document.contains(was.returnFocus)) was.returnFocus.focus();
  if (was?.type === "reveal") applySeasonTheme(store.ui.previewTheme || store.state.campaign?.current || null);
  if (was && (was.type === "chapter" || was.type === "reveal")) hooks.rerender(); // read marks changed
  hooks.rail();
}
export function updateOverlay(patch) {
  if (!STATE.current) return;
  Object.assign(STATE.current, patch);
  renderOverlay(true);
}

let lastRendered = null;
export function renderOverlay(force = false) {
  const root = $("#overlay-root");
  if (!root) return;
  const o = STATE.current;
  if (!o) { root.innerHTML = ""; lastRendered = null; return; }
  if (!force && !LIVE.has(o.type)) return;
  const r = RENDER[o.type];
  if (!r) return;
  // Keep typed text when the same overlay re-renders itself.
  const same = lastRendered === o;
  const values = same ? captureFields(root) : {};
  const focusName = same && document.activeElement && root.contains(document.activeElement) ? document.activeElement.name : null;
  const markup = String(r(o));
  // The same overlay updating itself (a choice picked, a timer state): change only what
  // differs. Overlays with mount hooks attach listeners, so they are drawn fresh.
  if (same && !MOUNT[o.type] && root.firstElementChild) morph(root, markup);
  else root.innerHTML = markup;
  if (!same) overlayIn(root);
  lastRendered = o;
  restoreFields(root, values);
  mountCharts(root);
  const mount = MOUNT[o.type];
  if (mount) mount(o);
  if (focusName) { const el = $(`#overlay-root [name="${CSS.escape(focusName)}"]`); if (el) { el.focus({ preventScroll: true }); return; } }
  if (force && !same) {
    const first = $("#overlay-root [autofocus]") || $("#overlay-root input:not([type=hidden]), #overlay-root textarea, #overlay-root .btn-gold");
    if (first) first.focus({ preventScroll: true });
  }
}

export function tickOverlay() {
  const o = STATE.current;
  if (!o) return;
  if (o.type === "arena") tickArena();
}

// Key handling for overlays. Returns true when the key was used.
export const overlays = {
  escape() {
    const o = STATE.current;
    if (!o) return false;
    if (o.type === "victory") { finishVictory(); return true; }
    if (o.type === "outcome") return true; // an outcome must be picked
    closeOverlay();
    return true;
  },
  key(e, typing) {
    const o = STATE.current;
    if (!o) return false;
    if (o.type === "story" && !typing) {
      if (e.key === "ArrowRight" || e.key === " ") { e.preventDefault(); storyStep(1); return true; }
      if (e.key === "ArrowLeft") { e.preventDefault(); storyStep(-1); return true; }
    }
    if (o.type === "victory" && (e.key === "Enter" || e.key === " ")) { e.preventDefault(); finishVictory(); return true; }
    if (o.type === "reveal" && !typing && e.key === "ArrowRight" && o.index < o.pages.length - 1) { e.preventDefault(); updateOverlay({ index: o.index + 1 }); return true; }
    if (o.type === "start" && !typing && /^[123]$/.test(e.key)) {
      e.preventDefault(); $(`#overlay-root .choice[data-energy="${["low", "medium", "high"][Number(e.key) - 1]}"]`)?.click(); return true;
    }
    if (o.type === "outcome" && !typing && /^[123]$/.test(e.key)) {
      e.preventDefault(); $(`#overlay-root [data-outcome="${["shipped", "progress", "stuck"][Number(e.key) - 1]}"]`)?.click(); return true;
    }
    return false;
  },
};

function modal(title, body, { wide = false, foot = "", sub = "" } = {}) {
  return html`<div class="scrim" data-action="scrim-close"><div class="modal${wide ? " wide" : ""}" role="dialog" aria-modal="true" aria-label="${title}">
    <div class="frame"><div class="frame-in">
      <div class="modal-head"><div><h2 class="modal-title">${title}</h2>${sub ? html`<p class="page-sub">${sub}</p>` : ""}</div>
      <button class="icon-btn" data-action="close-overlay" aria-label="${t("common.close")}">${ic("close")}</button></div>
      ${body}${foot ? html`<div class="modal-foot">${foot}</div>` : ""}
    </div></div></div></div>`;
}

// ── Start sheet (energy check) ─────────────────────────────────────────
function renderStart(o) {
  const champs = activeChampions();
  const c = champById(o.champion) || champs[0];
  const task = o.task ? (store.state.open_tasks || []).find((q) => q.id === o.task) : null;
  const dl = o.deadline ? (store.state.deadlines || []).find((d) => d.id === o.deadline) : null;
  const len = c ? c.default_duration : 25;
  const warm = store.rules?.match?.warmup_minutes || 10;
  const body = html`
    <div class="field"><span class="label">${t("match.pick_champion")}</span>
      <div class="champ-pick">${champs.map((x) => html`<button type="button" data-action="start-pick" data-champion="${x.id}" aria-pressed="${x.id === c?.id}">${champDot(x)}${x.name}</button>`)}</div>
    </div>
    <div class="field"><span class="label">${t("match.quest")}</span>
      <div class="muted" style="font-size:14px">${task ? task.title : dl ? dl.title : t("match.no_quest")}</div>
    </div>
    <div class="field"><span class="label">${t("match.energy")}</span>
      <div class="choice-grid">
        ${[["low", "1"], ["medium", "2"], ["high", "3"]].map(([lvl, k]) => {
          const min = lvl === "low" ? warm : energyMinutes(len, lvl);
          const note = lvl === "low" ? t("match.energy_note_low") : lvl === "high" && min > len ? t("match.energy_long") : t("match.energy_note_medium");
          return html`<button class="choice energy" data-action="start-energy" data-energy="${lvl}" aria-pressed="${o.energy === lvl}">
            <span class="c-head"><span class="c-title">${t(`match.energy_${lvl}`)}</span><kbd>${k}</kbd></span>
            <span class="c-len">${t("match.energy_minutes", { min })}</span>
            <span class="c-desc">${note}</span></button>`;
        })}
      </div>
    </div>
    ${o.energy === "low" ? html`<div class="notice sage" style="margin-top:16px">${ic("leaf", "lg")}<div class="grow"><div class="n-body" style="color:var(--ivory)">${t("match.warmup_offer")}</div></div></div>` : ""}`;
  const foot = o.energy === "low"
    ? html`<button class="btn" data-action="start-go" data-warmup="0" data-energy="low">${t("match.start_full", { min: len })}</button><button class="btn btn-gold" data-action="start-go" data-warmup="1" data-energy="low" autofocus>${ic("play", "sm")}${t("match.start_warmup")} · ${warm} ${t("common.min")}</button>`
    : o.energy
      ? html`<button class="btn btn-gold" data-action="start-go" data-warmup="0" data-energy="${o.energy}" autofocus>${ic("play", "sm")}${t("match.start_full", { min: energyMinutes(len, o.energy) })}</button>`
      : html`<button class="btn btn-gold" disabled>${ic("play", "sm")}${t("match.pick_energy_first")}</button>`;
  return modal(t("match.pick_title"), body, { foot });
}

// Energy sets the length (same rule as core/scoring.py match_minutes).
export function energyMinutes(base, energy) {
  const m = store.rules?.match || {};
  const factor = (m.energy_length || {})[energy] ?? 1;
  if (factor === 1) return base;
  const longer = Math.round((base * factor) / 5) * 5;
  return Math.max(base, Math.min(longer, m.long_match_max_minutes ?? longer));
}

// ── Arena: the running match ────────────────────────────────────────────
// UI pass U3 (November 22, 2026): League style. Gold frames, the Champion's own magic
// color flows. Quiet while you work; big moments only at the win, each quarter, and the
// full match.
function arenaNumbers() {
  const m = store.state.active_match;
  if (!m) return null;
  const total = m.planned_minutes * 60;
  const elapsed = matchElapsed(m);
  return { m, total, elapsed, left: Math.max(0, total - elapsed), progress: Math.min(1, elapsed / total) };
}
// The clock as one span per character, so each digit can roll when it changes.
function clockDigits(sec) {
  return [...clock(sec)].map((ch, i) => ch === ":" ? `<span class="sep">:</span>` : `<span class="dg" data-i="${i}">${ch}</span>`).join("");
}
const minWinSec = () => (store.rules?.match?.min_win_minutes || 10) * 60;
function arenaSub(n) {
  const toWin = minWinSec() - n.elapsed;
  if (n.m.is_warmup) return t("match.focused", { min: Math.floor(n.elapsed / 60) });
  return toWin <= 0 ? t("match.secured", { min: Math.floor(n.elapsed / 60) }) : t("match.counts_in", { time: clock(toWin) });
}
// The Champion's magic as CSS variables on the arena (see magicPalette in art.js).
function magicVars(color) {
  const p = magicPalette(color);
  return `--m-deep:${p.deep};--m-mid:${p.mid};--m-bright:${p.bright};--m-pale:${p.pale};--m-rgb:${p.rgb};--m-deep-rgb:${p.deepRgb};--m-mid-rgb:${p.midRgb};--m-pale-rgb:${p.paleRgb}`;
}
function stageRow(progress) {
  const st = stageStates(progress);
  const done = st.filter((s) => s.state === "done").length;
  return html`<div class="stages" id="arena-stages" role="img" aria-label="${t("match.stages_label", { done })}">
    <div class="st-track"><i id="st-fill" style="transform:scaleX(${Math.min(1, progress).toFixed(4)})"></i></div>
    ${st.map((s, i) => html`<div class="st ${s.state}${i === 3 ? " ult" : ""}" data-key="st${i}" style="--f:${s.fill.toFixed(4)}">${raw(stageIcon(i))}<span class="st-cd"></span></div>`)}
  </div>`;
}
function renderArena() {
  const n = arenaNumbers();
  if (!n) return "";
  const { m } = n;
  const c = champById(m.champion_id);
  const ringStyle = (store.ui.unlocks?.timerRing) ? "sunburst" : "deco";
  const counts = n.elapsed >= minWinSec();
  const winAt = m.is_warmup ? null : minWinSec() / n.total;
  queueMicrotask(startDialLoop);
  const rank = c?.rank ? `${c.rank.display_name} · ${c.rank.lp} ${t("common.lp")}` : "";
  return html`<section class="arena${n.left <= 60 ? " final" : ""}${counts ? " won" : ""}" role="dialog" aria-modal="true" aria-label="${t("match.running")}" style="${magicVars(m.champion_color || c?.color)}">
    ${raw(rays())}
    <div class="arena-mesh" aria-hidden="true"></div>
    <div class="arena-glow" aria-hidden="true"></div>
    <button class="btn btn-ghost arena-hide" data-action="close-overlay">${t("common.hide")}<kbd>Esc</kbd></button>
    <div class="arena-top">${c ? raw(crest(c.rank.crest_tier, 34)) : ""}
      <div><div class="name">${m.champion_name}</div>${rank ? html`<div class="rank">${rank}</div>` : ""}</div>
      ${m.is_warmup ? html`<span class="chip">${t("match.warmup")}</span>` : ""}</div>
    <div class="dial" id="arena-dial">${raw(dial(n.progress, { ring: ringStyle, winAt }))}
      <div class="dial-center">
        <div class="dial-time" id="arena-time" aria-hidden="true">${raw(clockDigits(n.left))}</div>
        <div class="dial-label" id="arena-label">${t("match.left_of", { min: m.planned_minutes })}</div>
        <div class="dial-sub${counts || m.is_warmup ? " won" : ""}" id="arena-sub"><i></i><span>${arenaSub(n)}</span></div>
      </div>
    </div>
    ${stageRow(n.progress)}
    <div class="arena-quest">
      <div class="q">${m.task_title || m.deadline_title || t("match.no_quest")}</div>
      ${m.next_action ? html`<div class="s"><span class="gold">${t("match.next_step")}:</span> ${m.next_action}</div>` : ""}
    </div>
    <div class="arena-actions" id="arena-actions">
      ${counts
        ? html`<button class="btn btn-magic lg" data-action="finish-now">${ic("check", "sm")}${t("match.finish")}</button>`
        : html`<button class="btn lg" data-action="end-match">${t("match.end")}</button>`}
    </div>
    <p class="hint arena-note">${t("match.pause_note")}</p>
  </section>`;
}

// The arc, the head, the trail, and the charging stage move every frame (a few
// attributes). Progress is read from the clock each frame, so all of it is right again
// the moment the Mac wakes.
let dialRaf = 0;
function startDialLoop() {
  if (dialRaf) return;
  const frame = () => {
    const n = arenaNumbers();
    const arc = document.getElementById("dialArc");
    if (!n || !arc || !arc.isConnected) { dialRaf = 0; return; }
    const off = (1 - n.progress).toFixed(5);
    for (const id of ["dialArc", "dialGlow", "dialCoreLine"]) document.getElementById(id)?.setAttribute("stroke-dashoffset", off);
    const head = document.getElementById("dialHead");
    if (head) {
      head.setAttribute("transform", `rotate(${(n.progress * 360).toFixed(3)} ${DIAL.c} ${DIAL.c})`);
      if (n.progress > 0) head.removeAttribute("opacity");
      const tf = `${Math.min(1, (n.progress * 360) / DIAL.trail).toFixed(4)} 2`;
      head.querySelectorAll(".trail").forEach((tr) => tr.setAttribute("stroke-dasharray", tf));
    }
    const st = stageStates(n.progress);
    document.querySelectorAll("#arena-stages .st.charge").forEach((el) => {
      const s = st[Number(el.dataset.key.slice(2))];
      if (s) el.style.setProperty("--f", s.fill.toFixed(4));
    });
    document.getElementById("st-fill")?.style.setProperty("transform", `scaleX(${n.progress.toFixed(4)})`);
    dialRaf = reduceMotion() ? (setTimeout(() => { dialRaf = 0; startDialLoop(); }, 1000), 1) : requestAnimationFrame(frame);
  };
  dialRaf = requestAnimationFrame(frame);
}

// Announcements live in their own layer on <body>, so a re-render of the arena never
// cuts one short. They hide by CSS when the arena is not on screen.
function arenaFx(cls, inner, ms, anchor) {
  const el = document.createElement("div");
  el.className = `arena-fx ${cls}`;
  el.setAttribute("role", "status");
  el.innerHTML = inner;
  const a = anchor && $(anchor);
  if (a) { const r = a.getBoundingClientRect(); el.style.top = `${Math.round(r.top + r.height / 2)}px`; }
  const arena = $(".arena");
  if (arena) el.setAttribute("style", `${el.getAttribute("style") || ""};${arena.getAttribute("style") || ""}`);
  document.body.appendChild(el);
  setTimeout(() => el.remove(), ms);
}
function flareStage(i) {
  const el = $(`#arena-stages [data-key="st${i}"]`);
  if (!el) return;
  el.classList.remove("flare"); void el.offsetWidth; el.classList.add("flare");
  setTimeout(() => el.classList.remove("flare"), 1600);
}
function pulseDial(cls, ms) {
  const d = $("#arena-dial");
  if (!d) return;
  d.classList.remove(cls); void d.offsetWidth; d.classList.add(cls);
  setTimeout(() => d.classList.remove(cls), ms);
}

// Moments fire only on a live change: reopening the arena later, or the Mac waking up
// past a moment, just shows the new state without replaying it.
let arenaLast = null;   // { at, counts, stage, id }
function tickArena() {
  const n = arenaNumbers();
  if (!n) { closeOverlay(); return; }
  startDialLoop();
  const prev = arenaLast && arenaLast.id === n.m.id && Date.now() - arenaLast.at < 2600 ? arenaLast : null;
  // Digits: only the ones that changed roll in.
  const timeEl = $("#arena-time");
  if (timeEl) {
    const text = clock(n.left);
    timeEl.querySelectorAll(".dg").forEach((d) => {
      const ch = text[Number(d.dataset.i)];
      if (ch !== undefined && d.textContent !== ch) {
        d.textContent = ch;
        d.classList.remove("roll");
        void d.offsetWidth;
        d.classList.add("roll");
      }
    });
    if (timeEl.textContent !== text) timeEl.innerHTML = clockDigits(n.left);  // the shape changed (1:00:00 to 59:59)
  }
  // Ticks take the magic color as the match runs; the newest one flares.
  const lit = Math.floor(n.progress * 60);
  document.querySelectorAll("#arena-dial .tk").forEach((tk) => {
    const on = Number(tk.dataset.i) < lit;
    if (on && !tk.classList.contains("on")) { tk.classList.add("on", "fresh"); setTimeout(() => tk.classList.remove("fresh"), 900); }
    else if (!on) tk.classList.remove("on");
  });
  document.querySelectorAll("#arena-dial .gem").forEach((g) => g.classList.toggle("on", Number(g.dataset.at) === 0 || Number(g.dataset.at) < n.progress));
  const sub = $("#arena-sub span");
  if (sub) sub.textContent = arenaSub(n);
  const counts = n.elapsed >= minWinSec();
  $(".win-mark")?.classList.toggle("won", counts);
  $("#arena-sub")?.classList.toggle("won", counts || n.m.is_warmup);
  $(".arena")?.classList.toggle("final", n.left <= 60);

  // Stages: the class change re-colors the row; a finished stage flares and says so.
  const states = stageStates(n.progress);
  $$("#arena-stages .st").forEach((el, i) => {
    for (const s of ["done", "charge", "lock"]) el.classList.toggle(s, states[i].state === s);
  });
  const stage = states.filter((s) => s.state === "done").length;
  if (prev && stage > prev.stage && stage < 4) {
    flareStage(stage - 1);
    pulseDial("ripple", 1500);
    const ar = $(".arena");
    if (ar) { ar.classList.add("announcing"); setTimeout(() => $(".arena")?.classList.remove("announcing"), 2300); }
    arenaFx("fx-toast", `<div class="fx-box"><span class="fx-rune">${stageIcon(stage - 1)}</span><span>${esc(t(`match.stage_${stage}`))}</span></div>`, 2600, ".arena-quest");
    chime("mark");
  }
  // The match starts to count: the banner, the diamond bursts, the ring flares once.
  if (prev && counts && !prev.counts && !n.m.is_warmup) {
    renderOverlay(true);
    pulseDial("burst", 2600);
    arenaFx("fx-banner", `<div class="band"><div class="big">${esc(t("match.win_banner"))}</div><div class="sm">${esc(t("match.win_banner_sub", { min: Math.round(minWinSec() / 60) }))}</div></div>`, 2700, "#arena-time");
    chime("win");
  } else if (arenaLast && counts !== arenaLast.counts) renderOverlay(true);
  arenaLast = { at: Date.now(), counts, stage, id: n.m.id };

  // The full match: the 4th stage fires, then the outcome opens.
  if (n.left <= 0 && !STATE.current.timeUp) {
    STATE.current.timeUp = true;
    const live = !!prev;
    if (live) {
      $(".arena")?.classList.add("fullmatch");
      flareStage(3);
      arenaFx("fx-banner fx-ult", `<div class="band"><div class="big">${esc(t("match.ult_banner"))}</div><div class="sm">${esc(t("match.ult_banner_sub", { min: n.m.planned_minutes }))}</div></div>`, 2700, "#arena-time");
      chime("promo");
    } else chime("end");
    setTimeout(() => openOverlay({ type: "outcome", outcome: "progress", fromTimer: true }), live && !reduceMotion() ? 2400 : live ? 900 : 0);
  }
}

// ── Outcome ──────────────────────────────────────────────────────────────
function renderOutcome(o) {
  const m = store.state.active_match;
  const lp = store.rules?.scoring?.outcome_lp || { shipped: 35, progress: 20, stuck: 10 };
  const choices = [["shipped", "1"], ["progress", "2"], ["stuck", "3"]];
  const body = html`
    <div class="choice-grid" role="radiogroup" aria-label="${t("outcome.title")}">
      ${choices.map(([k, key]) => html`<button type="button" class="choice" role="radio" data-action="pick-outcome" data-outcome="${k}" aria-pressed="${o.outcome === k}" aria-checked="${o.outcome === k}">
        <span class="row" style="justify-content:space-between;width:100%"><span class="c-title">${t(`outcomes.${k}`)}</span><kbd>${key}</kbd></span>
        <span class="c-desc">${t(`outcomes.${k}_desc`)}</span><span class="c-lp">${lp[k]} LP</span></button>`)}
    </div>
    <form data-submit="outcome" autocomplete="off" style="margin-top:18px">
      ${o.outcome === "stuck" ? html`<div class="field"><label for="blocker">${t("outcome.stuck_prompt")}</label><input id="blocker" class="input" name="blocker_note" maxlength="300" placeholder="${t("outcome.stuck_hint")}" autofocus></div>` : ""}
      <div class="field"><label for="note">${t("outcome.note")}</label><input id="note" class="input" name="note" maxlength="300" placeholder="${t("outcome.note_hint")}"></div>
      ${m && m.task_id ? html`<label class="row" style="margin-top:14px;font-size:14px;cursor:pointer"><input type="checkbox" name="complete_task" value="1" ${o.complete ? "checked" : ""} data-action="toggle-complete"> ${t("outcome.complete_quest")} <span class="faint">(${t("outcome.complete_hint")})</span></label>` : ""}
      <div class="modal-foot"><button class="btn btn-gold lg" type="submit">${t("outcome.save")}</button></div>
    </form>`;
  return html`<div class="scrim"><div class="modal" role="dialog" aria-modal="true" aria-label="${t("outcome.title")}"><div class="frame"><div class="frame-in">
    <div class="modal-head"><h2 class="modal-title">${t("outcome.title")}</h2></div>${body}</div></div></div></div>`;
}

// ── Victory ─────────────────────────────────────────────────────────────
function victoryLines(v) {
  const lines = [];
  const b = v.breakdown || {};
  if (b.base !== undefined) lines.push([t("victory.base", { outcome: t(`outcomes.${v.outcome}`) }), b.base]);
  if (b.first_win) lines.push([t("victory.first_win"), b.first_win]);
  if (b.placement) lines.push([t("victory.placement"), b.placement]);
  (v.bonuses || []).forEach((x) => lines.push([x.source === "weekly_goal" ? t("victory.weekly_goal") : t(`sources.${x.source}`), x.points]));
  return lines;
}
function renderVictory(o) {
  const v = o.victory;
  if (!v.is_win) {
    return html`<div class="victory" data-action="victory-skip"><div class="victory-card">
      <p class="victory-note">${t("victory.not_win")}</p>
      <button class="btn" data-action="victory-continue">${t("victory.continue")}</button>
      ${o.actionId ? html`<button class="btn btn-ghost sm" data-action="undo-match">${ic("undo", "sm")}${t("undo.undo_match")}</button>` : ""}</div></div>`;
  }
  const nr = v.new_rank, pr = v.prev_rank;
  const promo = v.is_promoted;
  const final = o.final || reduceMotion();
  const lines = victoryLines(v);
  const crestBlock = promo && !final
    ? html`<div class="old-l" style="position:absolute;inset:0">${raw(crest(pr.crest_tier, 170))}</div><div class="old-r" style="position:absolute;inset:0">${raw(crest(pr.crest_tier, 170))}</div><div class="new" style="position:absolute;inset:0">${raw(crest(nr.crest_tier, 170))}</div><span class="ring"></span>`
    : html`<div class="${final ? "" : "enter"}" style="position:absolute;inset:0">${raw(crest(nr.crest_tier, 170))}</div>`;
  const popIndex = !promo && v.marks_gained ? v.marks_after - 1 : -1;
  const weekly = v.weekly_after;
  const why = v.guard ? tObj("victory.why_no_lp")[v.guard] : null;
  return html`<div class="victory" data-action="victory-skip" role="dialog" aria-modal="true" aria-label="${t("victory.title")}">
    ${raw(rays(36))}
    <div class="victory-card">
      <div class="victory-word">${t("victory.title")}</div>
      <div class="victory-crest" style="--crest-mask:${crestMask(nr.crest_tier)}">${crestBlock}${final ? "" : html`<span class="sweep-band"></span>`}</div>
      ${promo ? html`<div class="promo-banner">${v.is_apex_promotion ? t("victory.apex", { tier: nr.tier }) : v.is_tier_promotion ? t("victory.tier", { tier: nr.tier }) : t("victory.promotion", { rank: nr.display_name })}</div>` : html`<div class="victory-rank">${nr.display_name}</div>`}
      ${nr.marks_total ? raw(marks(nr.marks, nr.marks_total, { large: true, pop: final ? -1 : popIndex })) : ""}
      <div class="victory-lp" id="victory-lp">${final ? `+${v.lp_earned}` : "+0"} <span style="font-size:24px">LP</span></div>
      ${v.lp_earned > 0 ? html`<p class="victory-embers">${raw(emberGem(18))}${t("rewards.victory_embers", { n: v.lp_earned * (store.rules?.shop?.embers_per_point || 1) })}</p>` : ""}
      ${why ? html`<p class="victory-note">${why}</p>` : ""}
      ${lines.length ? html`<div class="victory-lines">${lines.map(([label, pts], i) => html`<div style="animation-delay:${final ? 0 : 0.9 + i * 0.18}s"><span>${label}</span><b>+${pts}</b></div>`)}</div>` : ""}
      ${weekly && weekly.goal ? html`<p class="victory-note">${weekly.met ? t("victory.weekly_met", { wins: weekly.wins, goal: weekly.goal }) : t("victory.weekly", { wins: weekly.wins, goal: weekly.goal })}${v.daily_streak_after > v.daily_streak_before ? ` · ${t("victory.streak", { n: v.daily_streak_after })}` : ""}</p>` : ""}
      ${v.banked_exported ? html`<p class="hint">${t("victory.banked")}</p>` : ""}
      <button class="btn btn-gold" data-action="victory-continue" style="margin-top:10px">${t("victory.continue")}<kbd>Enter</kbd></button>
      ${o.actionId ? html`<button class="btn btn-ghost sm" data-action="undo-match">${ic("undo", "sm")}${t("undo.undo_match")}</button>` : ""}
    </div></div>`;
}
function mountVictory(o) {
  if (o.final || reduceMotion() || !o.victory.is_win) return;
  const el = $("#victory-lp");
  const target = o.victory.lp_earned;
  const start = performance.now() + 300;
  const dur = 900;
  const step = (now) => {
    if (!STATE.current || STATE.current.type !== "victory" || STATE.current.final) return;
    const p = Math.max(0, Math.min(1, (now - start) / dur));
    const eased = 1 - Math.pow(1 - p, 3);
    if (el) el.firstChild.nodeValue = `+${Math.round(target * eased)} `;
    if (p < 1) requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
  chime(o.victory.is_promoted ? "promo" : "win");
  clearTimeout(o.autoTimer);
  o.autoTimer = setTimeout(() => { if (STATE.current === o) { o.final = true; } }, 3000);
}
export function finishVictory() {
  const o = STATE.current;
  if (!o || o.type !== "victory") return;
  if (!o.final && o.victory.is_win) { o.final = true; renderOverlay(true); return; }
  const v = o.victory;
  if (!v.is_win) { closeOverlay(); return; }
  openOverlay({ type: "recall", kind: v.suggest_long_break ? "long" : "recall", started: null });
}

// ── Recall break ─────────────────────────────────────────────────────────
// A running break lives in store.ui.recall (and localStorage), not in the overlay:
// Hide keeps it going in the sidebar and the browser tab, like a match.
const RECALL_KEY = "ha.recall";
export function recallState() {
  if (store.ui.recall === undefined) {
    try { store.ui.recall = JSON.parse(localStorage.getItem(RECALL_KEY) || "null"); } catch { store.ui.recall = null; }
  }
  return store.ui.recall;
}
export function setRecall(r) {
  store.ui.recall = r;
  try { r ? localStorage.setItem(RECALL_KEY, JSON.stringify(r)) : localStorage.removeItem(RECALL_KEY); } catch { /* storage off */ }
}
export function recallLeft(r = recallState()) {
  return r && r.started ? Math.max(0, r.minutes * 60 - (Date.now() - r.started) / 1000) : null;
}
function recallMinutes(o) { return o.kind === "long" ? store.rules?.match?.long_break_minutes || 20 : store.rules?.match?.recall_break_minutes || 5; }
function renderRecall(o) {
  const r = recallState();
  const running = !!(r && r.started);
  const min = running ? r.minutes : recallMinutes(o);
  const kind = running ? r.kind : o.kind;
  const cp = store.rules?.care_points?.recall_break_finished || 2;
  const left = running ? recallLeft(r) : min * 60;
  const title = kind === "long" ? t("recall.long_title") : t("recall.title");
  const pct = running ? 1 - left / (min * 60) : 0;
  const body = html`
    <p class="muted">${kind === "long" ? t("recall.long_body", { n: store.state.matches_in_row, min }) : t("recall.body", { min, cp })}</p>
    <div class="recall-dial${running ? " running" : ""}${running && left <= 0 ? " done" : ""}" style="--p:${pct.toFixed(4)}">
      <div class="dial-time" id="recall-time">${clock(left)}</div>
    </div>`;
  const foot = running
    ? html`<button class="btn btn-ghost left" data-action="recall-skip">${t("recall.skip")}</button>
      ${left > 0 ? html`<button class="btn btn-ghost" data-action="close-overlay">${t("common.hide")}<kbd>Esc</kbd></button>` : ""}
      <button class="btn${left <= 0 ? " btn-gold" : ""}" id="recall-done" data-action="recall-done" ${left > 0 ? "disabled" : "autofocus"}>${ic("check", "sm")}${t("recall.done")}</button>`
    : html`<button class="btn btn-ghost left" data-action="recall-skip">${t("recall.skip")}</button><button class="btn btn-gold" data-action="recall-start" data-kind="${kind}" data-min="${min}" autofocus>${ic("coffee", "sm")}${kind === "long" ? t("recall.start_long", { min }) : t("recall.start")}</button>`;
  return modal(title, body, { foot });
}
// Every second: the dial in the overlay, the sidebar pill, and the chime at the end.
export function tickRecall() {
  const r = recallState();
  if (!r || !r.started) return;
  const left = recallLeft(r);
  const el = $("#recall-time");
  if (el) el.textContent = clock(left);
  const dial = $(".recall-dial");
  if (dial) dial.style.setProperty("--p", (1 - left / (r.minutes * 60)).toFixed(4));
  const pill = $("#recall-pill-time");
  if (pill) pill.textContent = left > 0 ? clock(left) : t("recall.ready");
  if (left <= 0 && !r.rang) {
    setRecall({ ...r, rang: true });
    chime("care");
    if (STATE.current?.type === "recall") renderOverlay(true);
    hooks.rail();
  }
}

// ── Quick capture palette ───────────────────────────────────────────────
function renderCapture(o) {
  const p = o.preview;
  const c = p ? champById(p.champion_id) : null;
  return html`<div class="scrim" data-action="scrim-close" style="align-items:start"><div class="palette" role="dialog" aria-modal="true" aria-label="${t("capture.title")}">
    <div class="frame"><div class="frame-in">
      <form data-submit="capture" autocomplete="off">
        <div class="palette-input">${ic("plus")}<input name="text" id="capture-input" placeholder="${t("capture.placeholder")}" maxlength="200" autofocus aria-label="${t("capture.title")}" value="${o.text || ""}"><kbd>Enter</kbd></div>
      </form>
      ${p && p.title ? html`<dl class="palette-preview">
        <dt>${t("capture.goes_to")}</dt><dd>${c ? html`${champDot(c)}${c.name}` : ""}</dd>
        <dt>${t("quests.title")}</dt><dd>${p.title}${p.is_main_quest ? html` <span class="chip gold">${t("capture.main")}</span>` : ""}</dd>
        <dt>${t("capture.due")}</dt><dd>${p.due_date ? shortDate(p.due_date) : html`<span class="faint">${t("capture.no_due")}</span>`}</dd>
      </dl>` : ""}
      <div class="palette-hint">${t("capture.hint")}</div>
    </div></div></div></div>`;
}
let captureTimer = null;
function mountCapture() {
  const input = $("#capture-input");
  if (!input) return;
  input.setSelectionRange(input.value.length, input.value.length);
  input.addEventListener("input", () => {
    clearTimeout(captureTimer);
    const text = input.value;
    captureTimer = setTimeout(async () => {
      if (!STATE.current || STATE.current.type !== "capture") return;
      if (!text.trim()) { updateOverlay({ text, preview: null }); return; }
      const p = await get(`/api/quick-capture/preview?text=${encodeURIComponent(text)}`).catch(() => null);
      if (STATE.current && STATE.current.type === "capture") updateOverlay({ text, preview: p });
    }, 160);
  });
}

// ── Forms ────────────────────────────────────────────────────────────────
function renderChampionForm(o) {
  const c = o.id ? champById(o.id) : null;
  const color = o.color || c?.color || COLORS[(store.state.champions.length - 1) % COLORS.length][0];
  const iconName = o.icon || c?.icon || "book";
  const rules = store.rules;
  const roles = ["School", "Work", "Health", "Personal"];
  const sections = ["data", "school", "social", "life"];
  const isVit = c && c.is_vitality;
  const body = html`<form data-submit="champion" autocomplete="off" id="champ-form">
    <div class="field"><label for="cf-name">${t("champion_form.name")}</label><input id="cf-name" class="input" name="name" maxlength="40" required value="${c?.name || ""}" ${isVit ? "readonly" : ""} autofocus><span class="hint">${t("champion_form.name_hint")}</span></div>
    ${isVit ? "" : html`<div class="grid2" style="margin-top:16px">
      <div class="field"><label for="cf-role">${t("champion_form.role")}</label><select id="cf-role" class="input" name="role">${roles.map((r) => html`<option value="${r}" ${(c?.role || "School") === r ? "selected" : ""}>${t(`champions.roles.${r}`)}</option>`)}</select></div>
      <div class="field"><label for="cf-banked">${t("champion_form.banked")}</label><select id="cf-banked" class="input" name="banked_section">${sections.map((r) => html`<option value="${r}" ${(c?.banked_section || "life") === r ? "selected" : ""}>${r}</option>`)}</select></div>
    </div>
    <div class="grid2" style="margin-top:16px">
      <div class="field"><label for="cf-goal">${t("champion_form.goal")}</label><input id="cf-goal" class="input" type="number" min="1" max="21" name="weekly_goal" value="${c?.weekly_goal || 4}"><span class="hint">${t("champion_form.goal_hint")}</span></div>
      <div class="field"><label for="cf-dur">${t("champion_form.duration")}</label><input id="cf-dur" class="input" type="number" min="10" max="120" step="5" name="default_duration" value="${c?.default_duration || rules.match.default_duration_minutes}"><span class="hint">${t("champion_form.duration_hint")}</span></div>
    </div>`}
    <div class="field" style="margin-top:16px"><span class="label">${t("champion_form.color")}</span>
      <div class="swatches">${COLORS.map(([hex, name]) => html`<button type="button" class="swatch" style="--c:${hex}" data-action="pick-color" data-color="${hex}" aria-pressed="${color.toUpperCase() === hex.toUpperCase()}" aria-label="${name}" data-tip="${name}"></button>`)}</div>
    </div>
    <div class="field" style="margin-top:16px"><span class="label">${t("champion_form.icon")}</span>
      <div class="icon-grid">${CHAMPION_ICONS.map((n) => html`<button type="button" data-action="pick-icon" data-icon="${n}" aria-pressed="${n === iconName}" aria-label="${n}">${ic(n)}</button>`)}</div>
    </div>
    ${c && !isVit ? html`<div class="field" style="margin-top:16px"><span class="label">${t("champion_form.mode")}</span>
      <div class="seg">${["ranked", "normal"].map((m) => html`<button type="button" data-action="pick-mode" data-mode="${m}" aria-pressed="${(o.mode || c.mode) === m}">${t(`champion_form.${m}`)}</button>`)}</div><span class="hint">${t("champion_form.mode_hint")}</span></div>` : ""}
    <input type="hidden" name="color" value="${color}"><input type="hidden" name="icon" value="${iconName}"><input type="hidden" name="mode" value="${o.mode || c?.mode || "ranked"}">
    <div class="modal-foot">
      ${c && !isVit ? html`<button type="button" class="btn btn-ghost left" data-action="${c.is_benched ? "activate-champion" : "bench-champion"}" data-id="${c.id}">${c.is_benched ? t("champions.activate") : t("champions.move_bench")}</button><button type="button" class="btn btn-ghost" data-action="retire-champion" data-id="${c.id}">${t("champions.retire")}</button>` : ""}
      <button type="button" class="btn" data-action="close-overlay">${t("common.cancel")}</button>
      <button type="submit" class="btn btn-gold">${c ? t("champion_form.save") : t("champion_form.create")}</button>
    </div></form>`;
  return modal(c ? t("champion_form.edit_title") : t("champion_form.create_title"), body);
}

function renderQuestForm(o) {
  const q = o.id ? (store.state.open_tasks || []).find((x) => x.id === o.id) : null;
  const champs = activeChampions().concat(store.state.champions.filter((c) => c.is_vitality));
  const cid = q?.champion_id || o.champion || champs[0]?.id;
  const body = html`<form data-submit="quest" autocomplete="off">
    <div class="field"><label for="qf-title">${t("quests.title")}</label><input id="qf-title" class="input" name="title" maxlength="140" required value="${q?.title || ""}" autofocus><span class="hint">${t("quests.title_hint")}</span></div>
    <div class="grid2" style="margin-top:16px">
      <div class="field"><label for="qf-c">${t("quests.champion")}</label><select id="qf-c" class="input" name="champion_id">${champs.map((c) => html`<option value="${c.id}" ${c.id === cid ? "selected" : ""}>${c.name}</option>`)}</select></div>
      <div class="field"><label for="qf-due">${t("quests.due")}</label><input id="qf-due" class="input" type="date" name="due_date" value="${q?.due_date || ""}"></div>
    </div>
    <div class="field" style="margin-top:16px"><label for="qf-size">${t("quests.size")}</label><select id="qf-size" class="input" name="size">${["small", "medium", "large"].map((sz) => html`<option value="${sz}" ${(q?.size || "small") === sz ? "selected" : ""}>${t(`quests.${sz}`)}</option>`)}</select></div>
    <div class="field" style="margin-top:16px"><label for="qf-step">${t("quests.first_step")}</label><input id="qf-step" class="input" name="physical_action" maxlength="200" value="${q?.physical_action || ""}" placeholder="${t("quests.first_step_hint")}"></div>
    ${q ? "" : html`<label class="row" style="margin-top:16px;font-size:14px;cursor:pointer"><input type="checkbox" name="is_main_quest" value="1"> ${t("quests.main")}</label>`}
    <input type="hidden" name="id" value="${q?.id || ""}">
    <div class="modal-foot">
      ${q ? html`<button type="button" class="btn btn-ghost left" data-action="archive-quest" data-id="${q.id}">${ic("archive", "sm")}${t("quests.archive")}</button>` : ""}
      <button type="button" class="btn" data-action="close-overlay">${t("common.cancel")}</button>
      <button type="submit" class="btn btn-gold">${q ? t("quests.save") : t("quests.add")}</button>
    </div></form>`;
  return modal(q ? t("quests.edit_title") : t("quests.add_title"), body);
}

function renderDeadlineForm(o) {
  const champs = activeChampions();
  const sizes = store.rules.deadlines.sizes;
  const size = o.size || "medium";
  const body = html`<form data-submit="deadline" autocomplete="off">
    <div class="field"><label for="df-t">${t("deadlines.name")}</label><input id="df-t" class="input" name="title" maxlength="120" required autofocus><span class="hint">${t("deadlines.name_hint")}</span></div>
    <div class="grid2" style="margin-top:16px">
      <div class="field"><label for="df-c">${t("deadlines.champion")}</label><select id="df-c" class="input" name="champion_id">${champs.map((c) => html`<option value="${c.id}">${c.name}</option>`)}</select></div>
      <div class="field"><label for="df-d">${t("deadlines.due")}</label><input id="df-d" class="input" type="date" name="due_date" required min="${store.state.now.logical_day}"></div>
    </div>
    <div class="field" style="margin-top:16px"><span class="label">${t("deadlines.size")}</span>
      <div class="seg">${["small", "medium", "large", "custom"].map((sz) => html`<button type="button" data-action="pick-size" data-size="${sz}" aria-pressed="${size === sz}">${sz === "custom" ? t("deadlines.size_custom") : t(`deadlines.size_${sz}`)}</button>`)}</div>
      ${size === "custom" ? html`<input class="input" type="number" name="estimate_matches" min="1" max="200" value="8" style="margin-top:8px;max-width:140px" aria-label="${t("deadlines.estimate")}">` : html`<input type="hidden" name="estimate_matches" value="${sizes[size]}">`}
      <input type="hidden" name="size" value="${size === "custom" ? "custom" : size}">
    </div>
    <div class="field" style="margin-top:16px"><label for="df-n">${t("deadlines.next_action")}</label><input id="df-n" class="input" name="next_action" maxlength="200" placeholder="${t("deadlines.next_hint")}"></div>
    <div class="modal-foot"><button type="button" class="btn" data-action="close-overlay">${t("common.cancel")}</button><button type="submit" class="btn btn-gold">${t("deadlines.save")}</button></div>
  </form>`;
  return modal(t("deadlines.form_title"), body);
}

function renderNodeForm(o) {
  const c = champById(o.champion);
  const branches = Object.keys(c?.branches || {});
  const body = html`<form data-submit="node" autocomplete="off">
    <div class="field"><label for="nf-b">${t("tree.branch")}</label>
      <input id="nf-b" class="input" name="branch_name" list="nf-branches" maxlength="40" value="${o.branch || branches[0] || ""}" required placeholder="${t("tree.branch_hint")}">
      <datalist id="nf-branches">${branches.map((b) => html`<option value="${b}">`)}</datalist>
      <span class="hint">${t("tree.branch_hint")}</span></div>
    <div class="field"><label for="nf-t">${t("tree.node_title")}</label><input id="nf-t" class="input" name="title" maxlength="80" required autofocus><span class="hint">${t("tree.node_hint")}</span></div>
    <input type="hidden" name="champion_id" value="${o.champion}">
    <div class="modal-foot"><button type="button" class="btn" data-action="close-overlay">${t("common.cancel")}</button><button type="submit" class="btn btn-gold">${t("tree.add_node")}</button></div>
  </form>`;
  return modal(t("tree.add_node"), body, { sub: c?.name });
}

function renderBusyForm(o) {
  const reasons = tObj("deadlines.busy_reasons");
  const body = html`<p class="muted">${t("deadlines.busy_hint")}</p>
    <div class="chips" style="margin-top:16px">${Object.entries(reasons).map(([k, label]) => html`<button class="btn sm" data-action="busy-reason" data-date="${o.date}" data-reason="${k}">${label}</button>`)}</div>`;
  return modal(`${t("deadlines.busy_title")}: ${shortDate(o.date)}`, body);
}

function renderConfirm(o) {
  const body = html`<p class="muted">${o.body || ""}</p>`;
  const foot = html`<button class="btn" data-action="close-overlay">${t("common.cancel")}</button><button class="btn btn-gold" data-action="confirm-yes" autofocus>${o.confirm || t("common.yes")}</button>`;
  return modal(o.title, body, { foot });
}

function renderPropose(o) {
  const body = html`<form data-submit="propose" autocomplete="off">
    <div class="field"><label for="pp-w">${t("codex.what")}</label><textarea id="pp-w" class="input" name="what" maxlength="200" required autofocus></textarea></div>
    <div class="field"><label for="pp-y">${t("codex.why")}</label><textarea id="pp-y" class="input" name="why" maxlength="400"></textarea></div>
    <input type="hidden" name="chapter_title" value="${o.chapter || ""}">
    <div class="modal-foot"><button type="button" class="btn" data-action="close-overlay">${t("common.cancel")}</button><button type="submit" class="btn btn-gold">${t("codex.send")}</button></div>
  </form>`;
  return modal(t("codex.propose_title"), body, { sub: o.chapter });
}

// ── Weekly Checkup ───────────────────────────────────────────────────────
const STEPS = ["look", "reflect", "plan", "commit"];
function trendIcon(tr) {
  const map = { up: ["trend_up", "checkup.trend_up"], down: ["trend_down", "checkup.trend_down"], steady: ["steady", "checkup.trend_steady"] };
  const [ico, key] = map[tr] || map.steady;
  return html`<span class="trend" data-tip="${esc(t(key))}">${ic(ico, "sm")}</span>`;
}
function renderCheckup(o) {
  const r = o.recap;
  const stepIdx = STEPS.indexOf(o.step);
  const stepper = html`<div class="stepper" role="tablist">${STEPS.map((st, i) => html`<button role="tab" data-action="checkup-step" data-step="${st}" aria-current="${st === o.step ? "step" : "false"}" class="${i < stepIdx ? "done" : ""}"><span>${i + 1}</span>${t(`checkup.steps.${st}`)}</button>`)}</div>`;
  let body = "";
  if (!r) body = html`<p class="muted">${t("common.loading")}…</p>`;
  else if (o.step === "look") {
    const metric = (label, value, tr, sub = "") => html`<div><div class="stat-label">${label}</div><div class="row" style="gap:8px"><span class="stat-value">${value}</span>${tr ? trendIcon(tr) : ""}</div>${sub ? html`<div class="stat-sub">${sub}</div>` : ""}</div>`;
    body = html`
      <p class="muted" style="margin-bottom:14px">${t("checkup.look_title", { date: shortDate(r.week_start) })} – ${shortDate(r.week_end)}</p>
      <div class="recap-grid">
        ${metric(t("stats.focus_hours"), `${r.focus_hours} h`, r.trends.focus_hours)}
        ${metric(t("stats.matches_won"), r.matches_won, r.trends.matches_won)}
        ${metric(t("stats.ship_rate"), `${Math.round(r.ship_rate)}%`, r.trends.ship_rate, `${r.shipped_count} shipped`)}
        ${metric(t("checkup.goals_met"), `${r.goals_met} of ${r.goals_total}`, r.trends.goals)}
        ${metric(t("stats.balance"), `${Math.round(r.balance_cp_percent)}% care`, r.trends.cp_percent, r.is_balanced_week ? t("board.balanced") : "")}
        ${metric(t("checkup.best_day"), r.best_day, null, `${t("stats.prime_rate")}: ${Math.round(r.prime_time_hit_rate)}%`)}
      </div>
      <div style="margin-top:18px">${bars(r.four_week_bars.map((b) => ({ label: shortDate(b.week_start), value: b.hours, highlight: b.is_target, tip: `${esc(t("stats.week_of", { date: shortDate(b.week_start) }))}: <b>${b.hours} h</b>` })), { height: 130, unit: "h" })}</div>
      <div class="notice" style="margin-top:16px">${ic("info", "lg")}<div class="grow"><div class="n-title">${t("checkup.top_blocker")}</div><div class="n-body">${r.has_blocker ? r.top_blocker : t("checkup.no_blocker")}</div></div></div>`;
  } else if (o.step === "reflect") {
    const pc = store.state.checkup.prev_change;
    body = html`<form id="checkup-reflect" autocomplete="off">
      ${pc ? html`<div class="field"><span class="label">${t("checkup.q_prev", { change: pc.text })}</span><div class="seg">${["yes", "partly", "no"].map((v) => html`<button type="button" data-action="checkup-prev" data-value="${v}" aria-pressed="${o.answers.prev_change_helped === v}">${t(`common.${v}`)}</button>`)}</div></div>` : ""}
      <div class="field"><label for="ck-w">${t("checkup.q_worked")}</label><input id="ck-w" class="input" name="worked_note" maxlength="200" value="${o.answers.worked_note || ""}"></div>
      <div class="field"><label for="ck-b">${t("checkup.q_blocked")}</label><input id="ck-b" class="input" name="blocked_note" maxlength="200" value="${o.answers.blocked_note ?? (r.has_blocker ? r.top_blocker : "")}"></div>
      <div class="field"><label for="ck-c">${t("checkup.q_change")}</label><input id="ck-c" class="input" name="change_note" maxlength="200" value="${o.answers.change_note || ""}"></div>
    </form>`;
  } else if (o.step === "plan") {
    const champs = store.state.champions.filter((c) => !c.is_vitality);
    const plans = o.plans;
    const modeOf = (c) => plans[c.id]?.mode || (c.is_benched ? "bench" : c.mode);
    const planned = champs.reduce((sum, c) => sum + (modeOf(c) === "ranked" ? Number(plans[c.id]?.weekly_goal ?? c.weekly_goal) || 0 : 0), 0);
    const pace = (store.state.deadlines || []).filter((d) => !d.is_done).reduce((s2, d) => s2 + (d.pace.matches_this_week || 0), 0);
    const capacity = Number(o.capacity || store.state.settings.capacity);
    const over = planned + pace > capacity;
    body = html`${checkupShifts(o)}<form id="checkup-plan" autocomplete="off">
      <div class="label" style="margin-bottom:6px">${t("checkup.plan_goals")}</div>
      ${champs.map((c) => html`<div class="plan-row"><span class="row" style="gap:8px">${champDot(c)}${c.name}</span>
        <input class="input" type="number" min="1" max="21" name="goal_${c.id}" value="${plans[c.id]?.weekly_goal ?? c.weekly_goal}" aria-label="${t("champion_form.goal")} ${c.name}" data-input="checkup-plan">
        <select class="input" name="mode_${c.id}" aria-label="${t("champion_form.mode")} ${c.name}" data-change="checkup-plan">${["ranked", "normal", "bench"].map((m) => html`<option value="${m}" ${(plans[c.id]?.mode || (c.is_benched ? "bench" : c.mode)) === m ? "selected" : ""}>${m === "bench" ? t("checkup.mode_bench") : t(`champion_form.${m}`)}</option>`)}</select></div>`)}
      <div class="notice ${over ? "amber" : ""}" style="margin-top:14px">${ic(over ? "info" : "check", "lg")}<div class="grow"><div class="n-body" style="color:var(--ivory)">${over ? t("deadlines.capacity_over", { planned: planned + pace, capacity }) : t("deadlines.capacity_line", { planned: planned + pace, capacity })}</div></div>
        <input class="input" type="number" min="1" max="80" name="capacity" value="${capacity}" style="width:80px" aria-label="${t("settings.capacity")}" data-input="checkup-plan"></div>
      ${(r.hints || []).length ? html`<div class="label" style="margin-top:18px">${t("checkup.hints")}</div>${r.hints.map((h, i) => o.hintDone?.[i] ? "" : html`<div class="hint-card">${ic("sparkle", "sm")}<span class="grow">${h.text}</span>${h.kind === "lower_goal" ? html`<button type="button" class="btn sm" data-action="checkup-hint" data-i="${i}" data-apply="1">${t("checkup.accept")}</button>` : ""}<button type="button" class="btn btn-ghost sm" data-action="checkup-hint" data-i="${i}">${t("checkup.ignore")}</button></div>`)}` : ""}
      <div class="field" style="margin-top:18px"><label for="ck-mq">${t("checkup.plan_main")}</label><select id="ck-mq" class="input" name="main_quest_id"><option value="">${t("checkup.no_main")}</option>${(store.state.open_tasks || []).map((q) => html`<option value="${q.id}" ${(o.answers.main_quest_id ?? (store.state.main_quest?.id || "")) === q.id ? "selected" : ""}>${q.title}</option>`)}</select></div>
    </form>`;
  } else {
    const champs = store.state.champions.filter((c) => !c.is_vitality);
    const mq = (store.state.open_tasks || []).find((q) => q.id === o.answers.main_quest_id);
    body = html`<div class="frame quiet"><div class="frame-in" style="padding:18px 20px">
      <div class="hero-kicker">${t("checkup.commit_title")}</div>
      <dl class="palette-preview" style="padding:10px 0 0">
        <dt>${t("checkup_card.change")}</dt><dd>${o.answers.change_note || "—"}</dd>
        <dt>${t("checkup_card.main")}</dt><dd>${mq ? mq.title : t("checkup.no_main")}</dd>
        <dt>${t("checkup.plan_schedule")}</dt><dd>${shiftsSummary(o)}</dd>
        <dt>${t("checkup_card.goals")}</dt><dd><span class="chips">${champs.map((c) => { const p = o.plans[c.id] || {}; const mode = p.mode || (c.is_benched ? "bench" : c.mode); return html`<span class="chip">${c.name}: ${mode === "bench" ? t("checkup.mode_bench") : mode === "normal" ? t("champion_form.normal") : (p.weekly_goal ?? c.weekly_goal)}</span>`; })}</span></dd>
      </dl></div></div>`;
  }
  const foot = html`
    <button class="btn btn-ghost left" data-action="checkup-skip">${o.step === "commit" ? t("common.close") : t("checkup.skip_step")}</button>
    ${stepIdx > 0 ? html`<button class="btn" data-action="checkup-back">${t("common.back")}</button>` : ""}
    ${o.step === "commit" ? html`<button class="btn btn-gold" data-action="checkup-commit">${t("checkup.commit")} · +${store.rules.care_points.weekly_checkup} CP</button>` : html`<button class="btn btn-gold" data-action="checkup-next">${t("common.next")}</button>`}`;
  return modal(t("checkup.title"), html`${stepper}${body}`, { wide: true, foot });
}

// Plan step: next week's shifts from your work schedule, and the healthy-week check.
function checkupShifts(o) {
  const sc = o.sched;
  if (!sc || !sc.data) return "";
  const days = sc.data.days.slice(0, 7);
  const n = Object.keys(sc.draft).length;
  const set = days.filter((d) => d.is_set).length;
  return html`<section class="ck-shifts-sec">
    <div class="row" style="justify-content:space-between;gap:12px;flex-wrap:wrap;margin-bottom:8px">
      <span class="label">${t("checkup.plan_shifts", { date: shortDate(sc.week) })}</span>
      <span class="row" style="gap:8px">${n
        ? html`<span class="chip warn">${(n === 1 ? t("schedule.unsaved_one") : t("schedule.unsaved", { n }))}</span><button class="btn btn-gold sm" data-action="checkup-shifts-save">${ic("check", "sm")}${t("checkup.save_shifts")}</button>`
        : html`<span class="faint" style="font-size:13px">${t("checkup.schedule_count", { n: set })}</span>`}</span>
    </div>
    <div class="ck-shifts">${days.map((d) => html`<div class="sched-day compact t-${d.type}${d.is_set ? "" : " unset"}${sc.draft[d.date] ? " draft" : ""}">
      <div class="sd-head"><span class="sd-wd">${weekdayName(d.date).slice(0, 3)}</span><span class="sd-date num">${shortDate(d.date)}</span></div>
      <div class="sd-types" role="group" aria-label="${shortDate(d.date)}">${["am", "pm", "full", "off"].map((ty) => html`<button type="button" data-action="checkup-shift" data-date="${d.date}" data-type="${ty}" aria-pressed="${d.is_set && d.type === ty}">${t(`schedule.types_short.${ty}`)}</button>`)}</div>
      <div class="sd-night"><span>${t("schedule.bed", { time: d.bedtime })}</span><span class="${d.short_after ? "short" : ""}">${t("schedule.sleep", { h: fmtHours(d.sleep_after) })}</span></div>
    </div>`)}</div>
    <p class="hint" style="margin:8px 0 0">${t("checkup.shifts_hint")}</p>
    ${healthPanel(sc.data.health[0], { action: "checkup-apply", blocked: n > 0 })}
  </section>`;
}

function shiftsSummary(o) {
  const h = o.sched?.data?.health?.[0];
  if (!h) return t("checkup.schedule_count", { n: store.state.schedule.next_week_set });
  const status = h.status === "healthy" ? t("schedule.health.healthy")
    : h.status === "planned" ? t("schedule.health.planned_short")
      : h.to_fix === 1 ? t("schedule.health.fix_one") : t("schedule.health.fix_many", { n: h.to_fix });
  return t("checkup.shifts_summary", { n: h.days_set, status });
}

// ── Story recap ──────────────────────────────────────────────────────────
const EMBLEM = { trophy: "trophy", champion: "champions", tree: "branch", books: "book", calendar: "calendar", seasons: "season", banked: "note", style: "sparkle", goal: "target", journey: "steps" };
function storyVisual(card) {
  if (EMBLEM[card.visual] && !card.journey) {
    return html`<span class="story-emblem" style="--c:${card.color || "var(--gold)"}" aria-hidden="true">${ic(EMBLEM[card.visual], "lg")}</span>`;
  }
  switch (card.visual) {
    case "crest": case "apex": return raw(crest(card.tier || "Iron", 120));
    case "flame": return raw(flame(8, 64));
    case "vitality": return raw(crest("Emerald", 90, { simple: true }));
    case "clock": return card.time_of_day ? raw(bars(card.time_of_day.map((v, h) => ({ label: h % 6 === 0 ? String(h).padStart(2, "0") : "", value: Math.round(v), tip: `${String(h).padStart(2, "0")}:00 · ${v} min` })), { height: 110, width: 420, unit: "min", compact: true })) : "";
    default: return "";
  }
}
function renderStory(o) {
  const card = o.cards[o.index];
  const last = o.index === o.cards.length - 1;
  let extra = "";
  if (card.ranks && card.ranks.length) extra = html`<div class="story-list">${card.ranks.map((r) => html`<div><span class="row" style="gap:8px"><span class="dot" style="--c:${r.color}"></span>${r.name}</span><b>${r.rank}</b></div>`)}</div>`;
  if (card.journey && card.journey.length) extra = html`<div class="story-list">${card.journey.map((j) => html`<div><span class="row" style="gap:8px"><span class="dot" style="--c:${j.color}"></span>${j.name}</span><span class="muted">${j.steps.map((s) => s.rank || "—").join(" · ")}</span></div>`)}</div>`;
  if (card.visual === "summary" && o.kind === "season") {
    const champs = store.state.champions.filter((c) => !c.is_vitality);
    extra = html`<div class="story-list">${champs.map((c) => html`<div><span class="row" style="gap:8px">${champDot(c)}${c.name}</span><span class="seg">
      <button data-action="roster-choice" data-id="${c.id}" data-choice="keep" aria-pressed="${!c.is_benched}">${t("season.keep")}</button>
      <button data-action="roster-choice" data-id="${c.id}" data-choice="bench" aria-pressed="${c.is_benched}">${t("season.bench")}</button>
      <button data-action="roster-choice" data-id="${c.id}" data-choice="retire">${t("season.retire")}</button></span></div>`)}</div>`;
  }
  if (card.input === "year_goal") {
    extra = html`<form data-submit="year-goal" class="row" style="width:100%;max-width:440px" autocomplete="off"><input class="input grow" name="year_goal" maxlength="120" placeholder="${t("season.goal_placeholder")}" value="${store.state.settings.year_goal || ""}"><button class="btn btn-gold" type="submit">${t("season.goal_save")}</button></form>`;
  }
  return html`<section class="story" role="dialog" aria-modal="true" aria-label="${o.title}">
    ${raw(rays(32))}
    <div class="story-bars">${o.cards.map((_, i) => html`<i class="${i <= o.index ? "on" : ""}"></i>`)}</div>
    <button class="icon-btn story-close" data-action="close-overlay" aria-label="${t("season.story_close")}">${ic("close")}</button>
    <div class="story-card" data-action="story-next">
      <div class="story-kicker">${o.title} · ${o.index + 1} / ${o.cards.length}</div>
      ${storyVisual(card)}
      <div class="story-title">${card.title}</div>
      <div class="story-stat${/^[\d+\-−]/.test(String(card.stat)) ? " is-num" : ""}">${card.stat}</div>
      <p class="story-sub">${card.subtitle}</p>
      ${extra}
    </div>
    <div class="story-nav">
      <button class="btn" data-action="story-prev" ${o.index === 0 ? "disabled" : ""}>${ic("left", "sm")}${t("season.story_prev")}</button>
      ${last ? html`<button class="btn btn-gold" data-action="close-overlay">${t("season.story_close")}</button>` : html`<button class="btn btn-gold" data-action="story-next">${t("season.story_next")}${ic("right", "sm")}</button>`}
    </div>
  </section>`;
}
export function storyStep(d) {
  const o = STATE.current;
  if (!o || o.type !== "story") return;
  const i = Math.max(0, Math.min(o.cards.length - 1, o.index + d));
  if (i !== o.index) updateOverlay({ index: i });
}

function renderLog() {
  const list = store.state.today_actions || [];
  const body = html`<p class="hint" style="margin-bottom:12px">${t("log.hint")}</p>
    ${list.length ? html`<div class="log-list">${list.map(actionRow)}</div>` : html`<p class="muted">${t("log.empty")}</p>`}`;
  return modal(t("log.title"), body);
}

function renderMore() {
  const links = [["schedule", "calendar"], ["season", "season"], ["rewards", "ember"], ["codex", "codex"], ["settings", "settings"]];
  return html`<div class="scrim sheet-scrim" data-action="scrim-close"><nav class="sheet" aria-label="${t("nav.more")}">
    ${links.map(([key, ico]) => html`<a href="#/${key}" data-action="close-overlay">${ic(ico)}<span>${t(`nav.${key}`)}</span></a>`)}
    <button data-action="open-capture">${ic("plus")}<span>${t("nav.capture")}</span></button>
  </nav></div>`;
}

// ── Rewards: edit a wish, and the claim moment (Revision 5, E1) ──────────
const fmtN = (n) => Number(n || 0).toLocaleString("en-US");

function renderWishForm(o) {
  const w = o.wish;
  const shop = store.rules?.shop || {};
  const body = html`<form data-submit="wish-edit" autocomplete="off">
    <div class="field"><label for="we-n">${t("rewards.name")}</label><input id="we-n" class="input" name="name" maxlength="${shop.name_max || 80}" value="${w.name}" required autofocus></div>
    <div class="field" style="margin-top:14px"><label for="we-p">${t("rewards.price")}</label>
      <div class="price-input">${raw(emberGem(16))}<input id="we-p" class="input num" name="price" type="number" min="${shop.price_min || 1}" max="${shop.price_max || 100000}" value="${w.price}" required></div></div>
    <div class="field" style="margin-top:14px"><label for="we-o">${t("rewards.note")}</label><input id="we-o" class="input" name="note" maxlength="${shop.note_max || 200}" value="${w.note || ""}"></div>
    <div class="modal-foot"><button type="button" class="btn" data-action="close-overlay">${t("common.cancel")}</button><button type="submit" class="btn btn-gold">${t("rewards.save")}</button></div>
  </form>`;
  return modal(t("rewards.edit_title"), body);
}

// Sparks that rise behind the claimed reward. Fixed per index, so a re-render does not jump.
function sparks(n) {
  let out = "";
  for (let i = 0; i < n; i++) {
    const x = (i * 37) % 100, d = ((i * 53) % 23) / 10, s = 3 + ((i * 7) % 5), drift = ((i * 29) % 60) - 30;
    out += `<i style="--x:${x}%;--d:${d}s;--s:${s}px;--drift:${drift}px"></i>`;
  }
  return `<div class="sparks" aria-hidden="true">${out}</div>`;
}

// Small gem shards that burst out when the stamp lands.
function shards(n) {
  let out = "";
  for (let i = 0; i < n; i++) {
    const a = (360 / n) * i + ((i * 17) % 11), dist = 70 + ((i * 23) % 40), s = 5 + ((i * 7) % 5);
    out += `<i style="--a:${a}deg;--dist:${dist}px;--s:${s}px;--d:${((i * 13) % 7) / 40}s"></i>`;
  }
  return `<span class="shards">${out}</span>`;
}

function renderClaim(o) {
  const w = o.wish;
  if (o.stage === "won") {
    const left = o.after;
    return html`<div class="claim-won" role="dialog" aria-modal="true" aria-label="${t("rewards.won_title")}: ${w.name}">
      ${raw(sparks(30))}
      <div class="claim-card">
        <div class="claim-seal" aria-hidden="true"><span class="trinket-rays"></span><span class="seal-ring"></span>${raw(shards(16))}${raw(emberGem(156, { setting: true, glint: true, halo: true, sparkle: true }))}</div>
        <div class="claim-stamp">${t("rewards.won_title")}</div>
        <h2 class="claim-name">${w.name}</h2>
        <div class="claim-price num">−${fmtN(w.price)} ${t("rewards.embers")}</div>
        <p class="claim-line">${w.hours ? t("rewards.won_line", { h: w.hours }) : t("rewards.won_line_no_hours")}</p>
        <p class="claim-left"><span class="num" id="claim-left">${fmtN(o.final ? left : o.before)}</span>${t("rewards.won_left", { n: "" })}</p>
        <button class="btn btn-gold" data-action="close-overlay" autofocus>${t("rewards.won_continue")}</button>
        ${o.actionId ? html`<button class="btn btn-ghost sm claim-undo" data-action="undo-claim">${ic("undo", "sm")}${t("common.undo")}</button>` : ""}
      </div>
    </div>`;
  }
  const bal = store.ui.shop?.embers.balance ?? store.state.embers?.balance ?? 0;
  return html`<div class="scrim" data-action="scrim-close"><div class="modal claim-ask" role="dialog" aria-modal="true" aria-label="${t("rewards.confirm_title")}">
    <div class="frame"><div class="frame-in">
      <div class="claim-ask-seal" aria-hidden="true">${raw(emberGem(84, { setting: true, halo: true, sparkle: true }))}</div>
      <h2 class="modal-title" style="text-align:center">${t("rewards.confirm_title")}</h2>
      <p class="claim-ask-name">${w.name}</p>
      <p class="muted" style="text-align:center">${t("rewards.confirm_body", { name: w.name, price: fmtN(w.price), left: fmtN(bal - w.price) })}</p>
      <div class="modal-foot" style="justify-content:center"><button class="btn" data-action="close-overlay">${t("rewards.confirm_no")}</button>
        <button class="btn btn-gold" data-action="wish-claim-confirm" autofocus>${raw(emberGem(15))}${t("rewards.confirm_yes")}</button></div>
    </div></div></div></div>`;
}

// A world project is finished: the same seal, with the region's name and what changed there.
function renderBuilt(o) {
  const p = o.project;
  const c = o.region.colors || {};
  const style = c.bg ? `--rc-bg:${c.bg};--rc-primary:${c.primary};--rc-text:${c.text};--rc-accent:${c.accent2}` : "";
  return html`<div class="claim-won built-won project-region" data-mode="${c.mode || "dark"}" style="${style}" role="dialog" aria-modal="true" aria-label="${t("rewards.built_title", { region: o.region.name })}: ${p.name}">
    ${raw(sparks(30))}
    <div class="claim-card">
      <div class="built-art" aria-hidden="true"><span class="trinket-rays"></span><span class="seal-ring"></span>${raw(shards(16))}${raw(projectArt({ ...p, id: `built-${p.id}`, done: true, pct: 100 }))}</div>
      <div class="claim-stamp">${t("rewards.built_label")}</div>
      <p class="built-region">${t("rewards.built_title", { region: o.region.name })}</p>
      <h2 class="claim-name">${p.name}</h2>
      <p class="claim-line built-line">${p.built}</p>
      <div class="claim-price num" style="margin-bottom:22px">${raw(emberGem(18))} ${t("rewards.built_cost", { n: fmtN(p.cost) })}</div>
      <button class="btn btn-gold" data-action="close-overlay" autofocus>${t("rewards.built_continue")}</button>
      ${o.actionId ? html`<button class="btn btn-ghost sm claim-undo" data-action="undo-claim">${ic("undo", "sm")}${t("common.undo")}</button>` : ""}
    </div>
  </div>`;
}

function mountClaim(o) {
  if (o.stage !== "won" || o.final || o._counting) return;
  o._counting = true;
  const el = $("#claim-left");
  if (!el || reduceMotion()) { o.final = true; if (el) el.textContent = fmtN(o.after); return; }
  const from = o.before, to = o.after, start = performance.now() + 900, dur = 1100;
  const step = (now) => {
    const k = Math.min(1, Math.max(0, (now - start) / dur));
    const eased = 1 - Math.pow(1 - k, 3);
    if (document.contains(el)) el.textContent = fmtN(Math.round(from + (to - from) * eased));
    if (k < 1 && document.contains(el)) requestAnimationFrame(step); else o.final = true;
  };
  requestAnimationFrame(step);
}

// ── Campaign: chapter reader, Legend page, season reveal (Revision 4, V2) ──
function campaignSeason(key) {
  const c = store.ui.campaign;
  if (!c) return null;
  return c.current?.key === key ? c.current : (c.past || []).find((p) => p.key === key) || null;
}
function verse(v, cls = "") {
  if (!v) return "";
  return html`<div class="verse ${cls}">${v.title ? html`<span class="verse-title">${v.title}</span>` : ""}${v.lines.map((l) => html`<span>${l || raw("&nbsp;")}</span>`)}</div>`;
}

function renderChapter(o) {
  const s = campaignSeason(o.key);
  const list = s ? s.chapters : [];
  const i = list.findIndex((c) => c.n === o.n);
  const ch = list[i];
  if (!ch) return modal(t("campaign.chapters"), html`<p class="muted">${t("common.loading")}…</p>`);
  const prev = list[i - 1], next = list[i + 1];
  return html`<div class="scrim reader-scrim" data-action="scrim-close"><article class="reader" role="dialog" aria-modal="true" aria-label="${ch.title}">
    <button class="icon-btn reader-close" data-action="close-overlay" aria-label="${t("common.close")}">${ic("close")}</button>
    <div class="reader-kicker">${s.name} · ${t("campaign.chapter_label", { n: roman(ch.n) })}</div>
    <h2 class="reader-title">${ch.title}</h2>
    <div class="reader-rule" aria-hidden="true"><i></i>${raw(emblem(s.kind, { size: 22 }))}<i></i></div>
    <div class="reader-text">${ch.text.split(/\n\s*\n/).map((p) => html`<p>${p}</p>`)}</div>
    <nav class="reader-nav">
      ${prev ? html`<button class="btn btn-ghost" data-action="open-chapter" data-key="${o.key}" data-n="${prev.n}">${ic("left", "sm")}${t("campaign.chapter_prev")}</button>` : html`<span></span>`}
      ${next ? html`<button class="btn btn-gold" data-action="open-chapter" data-key="${o.key}" data-n="${next.n}">${t("campaign.chapter_next")}${ic("right", "sm")}</button>`
        : html`<button class="btn btn-gold" data-action="close-overlay">${t("common.done")}</button>`}
    </nav>
  </article></div>`;
}
function mountChapter(o) {
  seen.markRead(o.key, o.n);
  const r = $("#overlay-root .reader");
  if (r && o._shownN !== o.n) { r.scrollTop = 0; o._shownN = o.n; }
}

function renderLegend(o) {
  const w = store.ui.campaign?.world;
  const lg = w?.legends.find((x) => x.id === o.id);
  if (!lg) return modal(t("campaign.tabs.legends"), html`<p class="muted">${t("campaign.legends_empty")}</p>`);
  const known = Object.fromEntries(w.legends.map((x) => [x.id, x.name]));
  const region = (w.regions || []).find((r) => r.id === lg.region);
  const debut = campaignSeason(lg.debut);
  const full = (lg.ties || []).length || lg.verse;
  const body = html`<div class="legend-page">
    <div class="legend-head">${raw(monogram(lg.name, 64))}<div>
      ${lg.title ? html`<div class="lg-title">${lg.title}</div>` : ""}
      <div class="faint" style="font-size:13px;margin-top:2px">${region ? t("campaign.from_region", { region: region.name }) : ""}${debut ? html` · ${t("campaign.met_in", { season: debut.name })}` : ""}</div>
    </div></div>
    <p class="legend-about">${lg.about}</p>
    ${(lg.bio || []).map((p) => html`<p>${p}</p>`)}
    ${full ? "" : html`<p class="hint legend-lock">${ic("lock", "sm")}<span>${t("campaign.legend_more_later")}</span></p>`}
    ${(lg.quotes || []).length ? html`<div class="legend-quotes"><div class="lc-label">${t("campaign.quotes")}</div>${lg.quotes.map((q) => html`<blockquote>${q}</blockquote>`)}</div>` : ""}
    ${verse(lg.verse, "center")}
    ${(lg.ties || []).length ? html`<div class="legend-ties"><div class="lc-label">${t("campaign.ties")}</div><dl class="factions">${lg.ties.map(([id, how]) => html`<dt>${known[id] || t("campaign.tie_unknown")}</dt><dd>${how}</dd>`)}</dl></div>` : ""}
  </div>`;
  return modal(lg.name, body, { wide: true });
}

// The season opening: the last season's ending (once), then the new season's mark, name and invocation.
function renderReveal(o) {
  const page = o.pages[o.index];
  const last = o.index === o.pages.length - 1;
  let inner;
  if (page.kind === "epilogue") {
    inner = html`<div class="reveal-page epilogue">
      <div class="reveal-kicker">${t("campaign.reveal_end", { name: page.season.name })}</div>
      <div class="verse center">${page.season.epilogue.title ? html`<span class="verse-title">${page.season.epilogue.title}</span>` : ""}${page.season.epilogue.lines.map((l, i) => html`<span style="--i:${i}">${l || raw("&nbsp;")}</span>`)}</div>
      ${page.season.gift ? html`<p class="reveal-gift">${ic("gem", "sm")}${t("campaign.reveal_gift", { name: page.season.gift.name })}</p>
        <p class="reveal-gift-lore">${page.season.gift.lore}</p>` : ""}
    </div>`;
  } else {
    const s = page.season;
    inner = html`<div class="reveal-page open">
      <div class="reveal-emblem">${raw(emblem(s.kind, { size: 180, tier: s.saga, draw: true }))}</div>
      <div class="reveal-kicker r1">${page.saga ? t("campaign.tier", { n: roman(page.saga.tier), name: page.saga.name }) : t("campaign.reveal_tier", { n: roman(s.saga) })} · ${t(`campaign.kinds.${s.kind}`)}</div>
      <h2 class="reveal-name r2">${s.name}</h2>
      <p class="reveal-tagline r3">${s.tagline}</p>
      <div class="verse center r4">${(s.invocation?.lines || []).map((l, i) => html`<span style="--i:${i}">${l || raw("&nbsp;")}</span>`)}</div>
    </div>`;
  }
  return html`<section class="reveal${o.index ? " turned" : ""}" role="dialog" aria-modal="true" aria-label="${page.season.name}">
    <div class="reveal-glow" aria-hidden="true"></div>
    <button class="btn btn-ghost sm reveal-skip" data-action="close-overlay">${t("campaign.reveal_skip")}</button>
    ${inner}
    <div class="reveal-foot">
      ${last ? html`<button class="btn btn-gold" data-action="close-overlay" autofocus>${page.kind === "epilogue" ? t("common.done") : t("campaign.reveal_enter")}</button>`
        : html`<button class="btn btn-gold" data-action="reveal-next" autofocus>${t("campaign.reveal_continue")}${ic("right", "sm")}</button>`}
    </div>
  </section>`;
}
// The ending wears the old season's colors; Continue turns the world to the new one.
function mountReveal(o) {
  const page = o.pages[o.index];
  if (o._themed !== o.index) { applySeasonTheme(page.season); o._themed = o.index; }
  if (page.kind === "epilogue") seen.setEpilogue(page.season.key);
  else seen.setReveal(page.season.key);
}

const RENDER = {
  chapter: renderChapter, legend: renderLegend, reveal: renderReveal,
  "wish-form": renderWishForm, claim: renderClaim, built: renderBuilt,
  more: renderMore,
  log: renderLog,
  start: renderStart, arena: renderArena, outcome: renderOutcome, victory: renderVictory, recall: renderRecall,
  capture: renderCapture, "champion-form": renderChampionForm, "quest-form": renderQuestForm, "deadline-form": renderDeadlineForm,
  "node-form": renderNodeForm, "busy-form": renderBusyForm, confirm: renderConfirm, propose: renderPropose,
  checkup: renderCheckup, story: renderStory,
};
function mountCheckup(o) {
  if (o._shownStep === o.step) return;
  o._shownStep = o.step;
  const first = $("#overlay-root .modal input:not([type=hidden]), #overlay-root .modal select") || $("#overlay-root .modal-foot .btn-gold");
  if (first) first.focus({ preventScroll: true });
}
const MOUNT = { victory: mountVictory, capture: mountCapture, checkup: mountCheckup, chapter: mountChapter, reveal: mountReveal, claim: mountClaim };
