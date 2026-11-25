// App entry: shell, router, actions, keyboard, refresh.
import { store, setState, onState, get, attempt, t, $, esc, initTooltips, clock, hooks, navigate, matchElapsed, captureFields, restoreFields, toast } from "./core.js";
import { icon } from "./icons.js";
import { renderToday } from "./views/today.js";
import { renderChampions, renderProfile, loadProfile } from "./views/champions.js";
import { renderDeadlines } from "./views/deadlines.js";
import { renderStats, loadStats } from "./views/stats.js";
import { renderSeason, loadSeason } from "./views/season.js";
import { renderRewards, loadRewards } from "./views/rewards.js";
import { renderCodex, loadCodex } from "./views/codex.js";
import { renderSettings, loadSettings } from "./views/settings.js";
import { renderSchedule, loadSchedule } from "./views/schedule.js";
import { overlays, openOverlay, overlayOpen, renderOverlay, tickOverlay, recallState, recallLeft, tickRecall } from "./overlays.js";
import { actions, submits, changes, inputs } from "./actions.js";
import { mountCharts } from "./charts.js";
import { applySeasonTheme } from "./theme.js";
import { initFeel, enterView } from "./feel.js";
import { morph } from "./morph.js";
import { emblem, seen, revealDue, revealPages } from "./campaign.js";
import { emberGem } from "./gem.js";

const ROUTES = {
  today: { render: renderToday, nav: "today" },
  champions: { render: renderChampions, nav: "champions" },
  champion: { render: renderProfile, load: loadProfile, nav: "champions" },
  deadlines: { render: renderDeadlines, nav: "deadlines" },
  schedule: { render: renderSchedule, load: loadSchedule, nav: "schedule" },
  stats: { render: renderStats, load: loadStats, nav: "stats" },
  season: { render: renderSeason, load: loadSeason, nav: "season" },
  rewards: { render: renderRewards, load: loadRewards, nav: "rewards" },
  codex: { render: renderCodex, load: loadCodex, nav: "codex" },
  settings: { render: renderSettings, load: loadSettings, nav: "settings" },
};
const NAV = [
  ["today", "today"], ["champions", "champions"], ["deadlines", "deadlines"], ["schedule", "calendar"], ["stats", "stats"],
  ["season", "season"], ["rewards", "ember"], ["codex", "codex"], ["settings", "settings"],
];

function parseHash() {
  const h = location.hash.replace(/^#\/?/, "");
  const [name, ...rest] = h.split("/");
  const route = ROUTES[name] ? name : "today";
  return { name: route, params: { id: rest.length ? decodeURIComponent(rest.join("/")) : null } };
}

// ── Shell ───────────────────────────────────────────────────────────────
function renderShell() {
  document.body.innerHTML = `
  <div class="shell">
    <nav class="rail" aria-label="Main">
      <a class="wordmark" href="#/today" aria-label="Habit Arena">
        <svg width="30" height="34" viewBox="0 0 30 34" aria-hidden="true"><path d="M15 1 L28 6 V17 C28 25 22 30.5 15 33 C8 30.5 2 25 2 17 V6 Z" fill="none" style="stroke:var(--gold)" stroke-width="1.4"/><path d="M15 9 L20 17 L15 25 L10 17 Z" style="fill:var(--gold)"/></svg>
        <span class="wordmark-text">HABIT ARENA<span class="wordmark-sub">Local · Season play</span></span>
      </a>
      <div class="nav" id="nav"></div>
      <div class="rail-foot" id="rail-foot"></div>
    </nav>
    <main class="main" id="view" tabindex="-1"></main>
  </div>
  <nav class="tabbar" id="tabbar" aria-label="Main"></nav>
  <div id="overlay-root"></div>
  <div class="toasts" id="toasts" aria-live="polite"></div>`;
  $(".wordmark-sub").textContent = t("tagline");
}

function renderRail() {
  const s = store.state;
  const current = ROUTES[store.route.name].nav;
  // Schedule badge: what you can still fix in weeks you have entered.
  const health = Object.values(s.schedule?.health || {}).filter((h) => h && h.days_set > 0);
  const toFix = health.reduce((n, h) => n + (h.to_fix || 0), 0);
  const badges = { today: s.is_checkup_ready ? "1" : "", deadlines: s.deadlines.filter((d) => !d.is_done && d.pace.status === "Behind").length || "", schedule: toFix || "" };
  morph($("#nav"), NAV.map(([key, ico]) => `<a href="#/${key}" ${current === key ? 'aria-current="page"' : ""}>${icon(ico)}<span class="lbl">${esc(t(`nav.${key}`))}</span>${badges[key] ? `<span class="badge">${badges[key]}</span>` : ""}</a>`).join(""), { animate: false });
  const m = s.active_match;
  const left = m ? Math.max(0, m.planned_minutes * 60 - matchElapsed(m)) : 0;
  morph($("#rail-foot"), `
    ${m && !overlayOpen("arena") ? `<button class="match-pill" data-action="open-arena">${icon("timer")}<span><span class="t" id="pill-time">${clock(left)}</span><span class="n" style="display:block">${esc(m.champion_name)}</span></span><i class="pill-bar" id="pill-bar" style="transform:scaleX(${Math.min(1, 1 - left / (m.planned_minutes * 60)).toFixed(4)})"></i></button>` : ""}
    ${recallPill()}
    ${seasonChip(s)}
    ${s.embers ? `<a class="level-row ember-row" href="#/rewards" data-tip="${esc(t("rewards.embers_help"))}"><span>${emberGem(15)}${esc(t("rewards.embers"))}</span><strong class="num">${Number(s.embers.balance).toLocaleString("en-US")}</strong></a>` : ""}
    <div class="level-row" data-tip="${esc(t("board.level_help", { points: s.account_points }))}"><span>${esc(t("board.level", { n: "" }).trim())}</span><strong class="num">${s.account_level}</strong></div>`);
  const tabs = [["today", "today"], ["champions", "champions"], ["deadlines", "deadlines"], ["stats", "stats"]];
  const moreOn = ["schedule", "season", "rewards", "codex", "settings"].includes(current);
  morph($("#tabbar"), tabs.map(([key, ico]) => `<a href="#/${key}" ${current === key ? 'aria-current="page"' : ""}>${icon(ico)}<span>${esc(t(`nav.${key}`))}</span></a>`).join("")
    + `<button data-action="open-more" ${moreOn ? 'aria-current="page"' : ""}>${icon("menu")}<span>${esc(t("nav.more"))}</span></button>`, { animate: false });
}

// ── Views ───────────────────────────────────────────────────────────────
// ?fresh=1 draws every update from scratch (to compare, or if morph ever misbehaves).
const freshMode = () => location.search.includes("fresh=1");
let lastRouteKey = "";
function renderView({ keepScroll = true } = {}) {
  const route = ROUTES[store.route.name];
  const view = $("#view");
  if (!view || !store.state) return;
  // Keep what the person is typing: values, focus, and caret survive a re-render.
  const typed = captureFields(view);
  const active = document.activeElement;
  const focusKey = active && view.contains(active) ? active.id || active.name : null;
  const caret = focusKey && typeof active.selectionStart === "number" ? [active.selectionStart, active.selectionEnd] : null;
  const y = window.scrollY;
  const markup = String(route.render(store.route.params));
  // A new page is drawn fresh (and plays its entrance); an update to the same page
  // changes only what differs, so nothing flashes and transitions can play.
  if (keepScroll && view.firstElementChild && !freshMode()) morph(view, markup);
  else view.innerHTML = markup;
  restoreFields(view, typed);
  if (focusKey) {
    const el = view.querySelector(`#${CSS.escape(focusKey)}`) || view.querySelector(`[name="${CSS.escape(focusKey)}"]`);
    if (el) { el.focus({ preventScroll: true }); if (caret && el.setSelectionRange) try { el.setSelectionRange(caret[0], caret[1]); } catch { /* not a text field */ } }
  }
  if (keepScroll) window.scrollTo(0, y);
  mountCharts(view);
}

async function onRoute() {
  const from = store.route.name;
  store.route = parseHash();
  // Leaving the Schedule with unsaved shifts: the draft stays, but say so and offer the way back.
  const unsaved = Object.keys(store.ui.scheduleDraft?.days || {}).length;
  if (from === "schedule" && store.route.name !== "schedule" && unsaved) {
    toast(unsaved === 1 ? t("schedule.left_unsaved_one") : t("schedule.left_unsaved", { n: unsaved }), { undo: false, timeout: 7000,
      action: { label: t("schedule.back_to"), run: () => navigate(`#/schedule/${store.ui.scheduleWeek || ""}`) } });
  }
  const key = `${store.route.name}/${store.route.params.id || ""}`;
  const changed = key !== lastRouteKey;
  lastRouteKey = key;
  renderRail();
  renderView({ keepScroll: !changed });
  if (changed) { window.scrollTo(0, 0); $("#view").focus({ preventScroll: true }); enterView($("#view")); }
  const route = ROUTES[store.route.name];
  if (route.load) { await attempt(() => route.load(store.route.params)); renderView(); }
  document.title = titleFor();
}

// A running Recall break shows in the sidebar like a match (it keeps going when hidden).
function recallPill() {
  const r = recallState();
  if (!r || !r.started || overlayOpen("recall") || store.state?.active_match) return "";
  const left = recallLeft(r);
  return `<button class="match-pill recall-pill${left <= 0 ? " ready" : ""}" data-action="open-recall">${icon("coffee")}<span><span class="t" id="recall-pill-time">${left > 0 ? clock(left) : esc(t("recall.ready"))}</span><span class="n" style="display:block">${esc(r.kind === "long" ? t("recall.long_title") : t("recall.title"))}</span></span></button>`;
}

function titleFor() {
  const m = store.state?.active_match;
  if (m) {
    const left = Math.max(0, m.planned_minutes * 60 - matchElapsed(m));
    return t("match.title_tag", { time: clock(left), name: m.champion_name });
  }
  const r = recallState();
  if (r && r.started) {
    const left = recallLeft(r);
    return left > 0 ? t("recall.title_tag", { time: clock(left) }) : t("recall.title_done");
  }
  return `${t(`nav.${ROUTES[store.route.name].nav}`)} — Habit Arena`;
}

// The rail's season chip: the campaign season's name when one is running.
function seasonChip(s) {
  const cur = s.campaign?.current;
  const week = cur ? cur.week : s.season.week_number;
  const name = cur ? cur.name : t("season.current", { n: s.season.number, theme: s.season.theme });
  const unread = cur ? cur.chapters.some((ch) => !seen.isRead(cur.key, ch.n)) : false;
  return `<a class="season-chip${cur ? " campaign" : ""}" href="#/season" aria-label="${esc(name)}">
      ${cur ? `<span class="s-mark">${emblem(cur.kind, { size: 26 })}</span>` : ""}
      <span class="s-text"><span class="s-name">${esc(name)}</span>
      <span class="s-week" style="display:block">${esc(t("season.week", { week, total: s.season.total_weeks }))}</span></span>
      ${unread ? `<span class="s-new" aria-hidden="true"></span>` : ""}
      <span class="meter" style="display:block"><i style="width:${Math.min(100, (week / s.season.total_weeks) * 100).toFixed(0)}%;background:var(--accent-2)"></i></span>
    </a>`;
}

// The season opening plays once, on its own, when a new campaign season has begun.
let revealing = false;
async function maybeReveal() {
  if (revealing || overlayOpen() || !revealDue(store.state.campaign)) return;
  revealing = true;
  try {
    store.ui.campaign = await get("/api/campaign");
    const pages = revealPages(store.ui.campaign);
    if (pages.length && !overlayOpen()) openOverlay({ type: "reveal", pages, index: 0, returnFocus: document.activeElement });
  } catch { /* the opening can wait for the next visit */ } finally { revealing = false; }
}

// ── Theme ─────────────────────────────────────────────────────────────────
// The campaign season's look wins; before 2027 the app keeps its own season colors.
function applyTheme() {
  const s = store.state;
  document.documentElement.dataset.season = s.season.theme;
  document.documentElement.classList.toggle("reduce-motion", !!s.reduce_motion);
  applySeasonTheme(store.ui.previewTheme || s.campaign?.current || null);
}

// ── Events ───────────────────────────────────────────────────────────────
function bindEvents() {
  document.addEventListener("click", async (e) => {
    if (store.ui.nodeMenu && !e.target.closest(".node-menu, [data-action='node-menu']")) {
      store.ui.nodeMenu = null;
      renderView();
    }
    const el = e.target.closest("[data-action]");
    if (!el || el.disabled) return;
    const fn = actions[el.dataset.action];
    if (!fn) return;
    // A click on a field, link, or submit button inside an action container
    // (the scrim, a story card) belongs to that control, not the container.
    const inner = e.target.closest("button, a, input, select, textarea, label");
    if (inner && inner !== el && el.contains(inner)) return;
    if (el.tagName === "A" && !el.getAttribute("href")) e.preventDefault();
    await attempt(() => fn(el, e));
  });
  document.addEventListener("change", async (e) => {
    const el = e.target.closest("[data-change]");
    const fn = el && changes[el.dataset.change];
    if (fn) await attempt(() => fn(el, e));
  });
  document.addEventListener("input", (e) => {
    const el = e.target.closest("[data-input]");
    const fn = el && inputs[el.dataset.input];
    if (fn) fn(el, e);
  });
  document.addEventListener("submit", async (e) => {
    const form = e.target.closest("form[data-submit]");
    if (!form) return;
    e.preventDefault();
    const fn = submits[form.dataset.submit];
    if (!fn) return;
    const data = Object.fromEntries(new FormData(form).entries());
    form.querySelectorAll("button[type=submit]").forEach((b) => (b.disabled = true));
    await attempt(() => fn(form, data));
    form.querySelectorAll("button[type=submit]").forEach((b) => (b.disabled = false));
  });
  document.addEventListener("keydown", onKey);
  window.addEventListener("hashchange", onRoute);
  document.addEventListener("visibilitychange", () => { if (!document.hidden) refresh(); });
}

let gPressed = 0;
function onKey(e) {
  const tag = (e.target.tagName || "").toUpperCase();
  const typing = ["INPUT", "TEXTAREA", "SELECT"].includes(tag) || e.target.isContentEditable;
  if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") { e.preventDefault(); actions["open-capture"](); return; }
  // Cmd+Z undoes your last action today; Shift+Cmd+Z brings it back.
  // Inside a text field, the browser's own text undo keeps working.
  if ((e.metaKey || e.ctrlKey) && !e.altKey && e.key.toLowerCase() === "z" && !typing && !overlayOpen()) {
    e.preventDefault();
    attempt(() => actions[e.shiftKey ? "redo-last" : "undo-last"]());
    return;
  }
  if (e.key === "Escape") { if (overlays.escape()) e.preventDefault(); return; }
  if (overlays.key(e, typing)) return;
  if (typing || e.metaKey || e.ctrlKey || e.altKey) return;
  if (overlayOpen()) return;
  const k = e.key;
  if (k === " ") { e.preventDefault(); actions["start-match"](null); return; }
  if (k === "n" || k === "N") { e.preventDefault(); actions["add-quest"](); return; }
  if (k === "?") { e.preventDefault(); navigate("#/codex"); return; }
  if (/^[1-5]$/.test(k)) {
    const champs = store.state.champions.filter((c) => !c.is_vitality && !c.is_benched);
    const c = champs[Number(k) - 1];
    if (c) { e.preventDefault(); actions["start-match"](null, null, { champion: c.id }); }
    return;
  }
  if (k === "g") { gPressed = Date.now(); return; }
  if (Date.now() - gPressed < 900) {
    const map = { t: "#/today", c: "#/champions", d: "#/deadlines", s: "#/stats" };
    if (map[k]) { e.preventDefault(); navigate(map[k]); }
    gPressed = 0;
  }
}

// ── Refresh: catch iPhone events, day changes, Checkup window ───────────
async function refresh() {
  try {
    const s = await get("/api/state");
    setState(s);
  } catch { /* offline: keep the last state */ }
}

function startTimers() {
  setInterval(() => { if (!document.hidden && !overlayOpen("form")) refresh(); }, 20000);
  setInterval(() => {
    const m = store.state?.active_match;
    if (m) {
      const pill = $("#pill-time");
      const left = Math.max(0, m.planned_minutes * 60 - matchElapsed(m));
      if (pill) pill.textContent = clock(left);
      const bar = $("#pill-bar");
      if (bar) bar.style.transform = `scaleX(${Math.min(1, 1 - left / (m.planned_minutes * 60)).toFixed(4)})`;
    }
    tickRecall();
    if (m || recallState()?.started) document.title = titleFor();
    tickOverlay();
  }, 1000);
}

async function boot() {
  try {
    store.locale = await get("/api/locales");
    store.rules = await get("/api/rules");
    setState(await get("/api/state"));
  } catch (err) {
    document.body.innerHTML = `<div style="padding:40px;max-width:560px;font:16px/1.5 -apple-system,sans-serif;color:#ECE6D8">${esc(err.message || "Can't reach the app server. Start it with ./run.sh.")}</div>`;
    return;
  }
  renderShell();
  hooks.rerender = () => renderView();
  hooks.refresh = refresh;
  hooks.rail = () => renderRail();
  hooks.reload = async () => {
    const route = ROUTES[store.route.name];
    if (route.load) await attempt(() => route.load(store.route.params));
    renderView();
  };
  initTooltips();
  initFeel();
  bindEvents();
  // ?preview=2027-S1 shows a season's look (sealed seasons only in dev mode).
  const preview = new URLSearchParams(location.search).get("preview");
  if (preview) store.ui.previewTheme = await get(`/api/campaign/preview?key=${encodeURIComponent(preview)}`).catch(() => null);
  applyTheme();
  onState(() => { applyTheme(); renderRail(); renderView(); renderOverlay(); if (!store.state.active_match) maybeReveal(); });
  await onRoute();
  startTimers();
  get("/api/unlocks").then((u) => {
    const on = (id) => !!(u.calendar || []).find((x) => x.id === id && x.unlocked);
    store.ui.unlocks = { timerRing: on("timer_ring"), victory: on("victory_animation"), border: on("profile_border") };
  }).catch(() => {});
  // An NFC tag or Shortcut can open /start?champion=ID
  const startId = new URLSearchParams(location.search).get("start");
  if (startId) {
    history.replaceState(null, "", location.pathname + location.hash);
    actions["start-match"](null, null, { champion: startId, skipEnergy: false });
  } else if (store.state.active_match) {
    openOverlay({ type: "arena" });
  } else {
    maybeReveal();
  }
}

boot();
