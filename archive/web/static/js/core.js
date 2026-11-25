// Core helpers: HTML templating, API calls, app store, wording, toasts, sound.

// ── HTML templating with automatic escaping ───────────────────────────
export class Safe { constructor(s) { this.s = s; } toString() { return this.s; } }
export const raw = (s) => new Safe(String(s ?? ""));
export const esc = (v) => String(v ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
function fmt(v) {
  if (v === null || v === undefined || v === false) return "";
  if (v instanceof Safe) return v.s;
  if (Array.isArray(v)) return v.map(fmt).join("");
  return esc(v);
}
export function html(strings, ...vals) {
  let out = "";
  strings.forEach((s, i) => { out += s; if (i < vals.length) out += fmt(vals[i]); });
  return new Safe(out);
}
export const $ = (sel, root = document) => root.querySelector(sel);
export const $$ = (sel, root = document) => [...root.querySelectorAll(sel)];

// ── Store ──────────────────────────────────────────────────────────────
export const store = { state: null, locale: {}, rules: null, route: { name: "today", params: {} }, ui: {} };
const listeners = new Set();
export function onState(fn) { listeners.add(fn); return () => listeners.delete(fn); }
export function setState(state) {
  if (!state || !state.champions) return;
  store.state = state;
  listeners.forEach((fn) => fn(state));
}

// ── Wording (locales/en.json) ──────────────────────────────────────────
export function t(key, vars) {
  const val = key.split(".").reduce((o, k) => (o == null ? undefined : o[k]), store.locale);
  let s = typeof val === "string" ? val : key;
  if (vars) s = s.replace(/\{(\w+)\}/g, (m, k) => (vars[k] !== undefined ? vars[k] : m));
  return s;
}
export const tObj = (key) => key.split(".").reduce((o, k) => (o == null ? undefined : o[k]), store.locale) || {};

// ── API ────────────────────────────────────────────────────────────────
export class ApiError extends Error { constructor(msg, code) { super(msg); this.code = code; } }
export async function get(path) {
  let res;
  try { res = await fetch(path, { cache: "no-store" }); } catch { throw new ApiError(t("common.offline"), "offline"); }
  const data = await res.json().catch(() => ({}));
  if (!res.ok || data.success === false) throw new ApiError(errorText(data), data.code);
  return data;
}
// Server errors carry a code; the wording comes from locales/en.json when it has one.
function errorText(data) {
  const key = data.code ? `errors.${data.code}` : "";
  const local = key ? t(key) : key;
  return key && local !== key ? local : data.error || t("common.error");
}
export async function post(path, body = {}) {
  let res;
  try {
    res = await fetch(path, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
  } catch { throw new ApiError(t("common.offline"), "offline"); }
  const data = await res.json().catch(() => ({}));
  if (!res.ok || data.success === false) { store.pendingUndo = null; throw new ApiError(errorText(data), data.code); }
  // A logging click returns its action; the toast that follows offers Undo.
  store.pendingUndo = data.action ? { action: data.action, at: Date.now() } : null;
  if (data.state) setState(data.state);
  return data;
}
// Run an action, show its error as a toast, never throw to the caller.
export async function attempt(fn) {
  try { return await fn(); } catch (err) { toast(err.message || t("common.error"), { error: true }); return null; }
}

// ── Toasts ─────────────────────────────────────────────────────────────
export const undoHooks = { undo: null };
export function toast(message, { error = false, action = null, timeout = 3800, undo = true } = {}) {
  const root = $("#toasts");
  if (!root) return;
  const pending = store.pendingUndo;
  store.pendingUndo = null;
  if (!error && undo && !action && pending && Date.now() - pending.at < 2500 && undoHooks.undo) {
    action = { label: t("common.undo"), run: () => undoHooks.undo(pending.action.id) };
    timeout = Math.max(timeout, 7000);
  }
  const el = document.createElement("div");
  el.className = "toast" + (error ? " err" : "");
  el.setAttribute("role", error ? "alert" : "status");
  el.innerHTML = `<svg class="icon sm" viewBox="0 0 24 24"><path d="${error ? "M12 8v5M12 16.5v.01M12 3l9.5 17h-19z" : "M5 12.5l4.2 4.2L19 7"}"/></svg><span>${esc(message)}</span>`;
  if (action) {
    const b = document.createElement("button");
    b.textContent = action.label;
    b.onclick = () => { action.run(); el.remove(); };
    el.appendChild(b);
  }
  root.appendChild(el);
  // Leave softly: fade for a moment before removal.
  setTimeout(() => el.classList.add("out"), Math.max(0, timeout - 220));
  setTimeout(() => el.remove(), timeout);
}

// ── Formatting ─────────────────────────────────────────────────────────
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const WEEKDAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];
export function parseDay(iso) { const [y, m, d] = iso.slice(0, 10).split("-").map(Number); return new Date(y, m - 1, d); }
export function dayDiff(isoA, isoB) { return Math.round((parseDay(isoA) - parseDay(isoB)) / 86400000); }
export function shortDate(iso) { const d = parseDay(iso); return `${MONTHS[d.getMonth()]} ${d.getDate()}`; }
export function longDate(iso) { const d = parseDay(iso); return `${MONTHS[d.getMonth()]} ${d.getDate()}, ${d.getFullYear()}`; }
export function weekdayName(iso) { const d = parseDay(iso); return WEEKDAYS[(d.getDay() + 6) % 7]; }
export function addDays(iso, n) { const d = parseDay(iso); d.setDate(d.getDate() + n); return isoOf(d); }
export function isoOf(d) { return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`; }
export function dueLabel(due, today) {
  if (!due) return null;
  const diff = dayDiff(due, today);
  if (diff < 0) return { text: t("common.overdue"), cls: "late" };
  if (diff === 0) return { text: t("common.today"), cls: "soon" };
  if (diff === 1) return { text: t("common.tomorrow"), cls: "soon" };
  if (diff < 7) return { text: weekdayName(due).slice(0, 3), cls: "" };
  return { text: shortDate(due), cls: "" };
}
export function hours(mins) { const h = mins / 60; return h >= 10 ? Math.round(h).toString() : (Math.round(h * 10) / 10).toString(); }
export function clock(seconds) {
  const s = Math.max(0, Math.round(seconds));
  const m = Math.floor(s / 60), r = s % 60;
  return `${String(m).padStart(2, "0")}:${String(r).padStart(2, "0")}`;
}
export const plural = (n, one, many) => (n === 1 ? one : many);

// ── Tooltips: any element with data-tip ────────────────────────────────
let tipEl = null;
export function initTooltips() {
  document.addEventListener("pointermove", (e) => {
    const target = e.target.closest ? e.target.closest("[data-tip]") : null;
    if (!target) { if (tipEl) tipEl.style.display = "none"; return; }
    if (!tipEl) { tipEl = document.createElement("div"); tipEl.className = "tip"; document.body.appendChild(tipEl); }
    tipEl.innerHTML = target.getAttribute("data-tip");
    tipEl.style.display = "block";
    const w = tipEl.offsetWidth, h = tipEl.offsetHeight;
    let x = e.clientX + 14, y = e.clientY - h - 10;
    if (x + w > window.innerWidth - 8) x = e.clientX - w - 14;
    if (y < 8) y = e.clientY + 16;
    tipEl.style.left = `${x}px`; tipEl.style.top = `${y}px`;
  });
  document.addEventListener("pointerleave", () => { if (tipEl) tipEl.style.display = "none"; });
}

// ── Sound: quiet synthesized chimes, off by default ────────────────────
let audioCtx = null;
export function chime(kind = "win") {
  if (!store.state || !store.state.settings || !store.state.settings.sound) return;
  try {
    audioCtx = audioCtx || new (window.AudioContext || window.webkitAudioContext)();
    const now = audioCtx.currentTime;
    const notes = { win: [659.25, 987.77], mark: [880], promo: [523.25, 659.25, 783.99, 1046.5], end: [783.99, 659.25], care: [587.33, 880] }[kind] || [880];
    notes.forEach((f, i) => {
      const o = audioCtx.createOscillator(), g = audioCtx.createGain();
      o.type = "sine"; o.frequency.value = f;
      const s = now + i * 0.11;
      g.gain.setValueAtTime(0.0001, s);
      g.gain.exponentialRampToValueAtTime(0.06, s + 0.02);
      g.gain.exponentialRampToValueAtTime(0.0001, s + 0.9);
      o.connect(g); g.connect(audioCtx.destination); o.start(s); o.stop(s + 0.95);
    });
  } catch { /* sound is optional */ }
}

export function reduceMotion() {
  return document.documentElement.classList.contains("reduce-motion") || window.matchMedia("(prefers-reduced-motion: reduce)").matches;
}

// ── Form values that survive a re-render ──────────────────────────────
// A field keeps what the person typed only if the new render did not change
// that field's own starting value (state-driven changes win).
function fieldDefault(el) {
  if (el.tagName === "SELECT") { const o = el.querySelector("option[selected]") || el.options[0]; return o ? o.value : ""; }
  return el.defaultValue;
}
export function captureFields(root) {
  const out = {};
  root.querySelectorAll("input:not([type=hidden]):not([type=checkbox]):not([type=radio]), textarea, select").forEach((el) => {
    const key = el.id || el.name;
    if (key && el.value !== fieldDefault(el)) out[key] = { value: el.value, def: fieldDefault(el) };
  });
  return out;
}
export function restoreFields(root, saved) {
  Object.entries(saved).forEach(([key, { value, def }]) => {
    const el = root.querySelector(`#${CSS.escape(key)}`) || root.querySelector(`[name="${CSS.escape(key)}"]`);
    if (el && fieldDefault(el) === def) el.value = value;
  });
}

// ── Hooks set by main.js (avoids import loops) ─────────────────────────
export const hooks = { rerender: () => {}, refresh: async () => {}, rail: () => {}, reload: async () => {} };
export function navigate(path) { location.hash = path; }
export function matchElapsed(m) {
  const started = Date.parse(m.start_time);
  return Number.isFinite(started) ? (Date.now() - started) / 1000 : m.elapsed_seconds;
}
