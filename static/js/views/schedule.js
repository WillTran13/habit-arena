// Schedule: your work shifts, day by day (Revision 3, chunk S1).
// You edit two weeks as a draft, then save in one click (one undoable action).
// While you edit, the server previews bedtime, sleep, and prime hours.
import { html, t, store, get, post, shortDate, weekdayName, addDays } from "../core.js";
import { ic } from "../components.js";

export const TYPES = ["am", "pm", "full", "off"];

// The draft holds unsaved days by date. It survives moving between weeks.
export async function loadSchedule(params) {
  store.ui.scheduleDraft = store.ui.scheduleDraft || { days: {} };
  const week = params.id || store.ui.scheduleWeek || store.state.now.week_start;
  const saved = await get(`/api/schedule?week=${encodeURIComponent(week)}`);
  store.ui.scheduleSaved = Object.fromEntries(saved.days.map((d) => [d.date, d]));
  store.ui.scheduleWeek = saved.week_start;
  store.ui.scheduleTimes = null;
  if (draftCount()) await previewSchedule();
  else store.ui.schedule = saved;
}

// Ask the server for the two weeks with the draft on top. Nothing is saved.
export async function previewSchedule() {
  const days = draftList();
  store.ui.schedule = days.length
    ? await post("/api/schedule/preview", { week_start: store.ui.scheduleWeek, days })
    : await get(`/api/schedule?week=${encodeURIComponent(store.ui.scheduleWeek)}`);
}

export function draftList() {
  return Object.entries(store.ui.scheduleDraft?.days || {}).map(([date, d]) => ({ date, ...d }));
}

// Change one day in the draft. A change back to the saved value drops out of the draft.
export function setDraftDay(date, change) {
  const saved = store.ui.scheduleSaved?.[date];
  const defaults = store.ui.schedule?.defaults || {};
  const days = store.ui.scheduleDraft.days;
  let same = false;
  if (saved) {
    if (change.type === "unset") same = !saved.is_set;
    else if (change.type === "off") same = saved.is_set && saved.type === "off";
    else {
      const start = change.start || defaults[change.type]?.start;
      const end = change.end || defaults[change.type]?.end;
      same = saved.is_set && saved.type === change.type && saved.start === start && saved.end === end;
    }
  }
  if (same) delete days[date];
  else days[date] = change;
}

export function draftCount() {
  return Object.keys(store.ui.scheduleDraft?.days || {}).length;
}

export function renderSchedule() {
  const data = store.ui.schedule;
  const head = html`<header class="page-head"><div><h1 class="page-title">${t("schedule.title")}</h1><p class="page-sub">${t("schedule.subtitle")}</p></div></header>`;
  if (!data) return html`<div class="page">${head}<p class="muted">${t("common.loading")}…</p></div>`;
  const weeks = [data.days.slice(0, 7), data.days.slice(7, 14)];
  const n = draftCount();
  const thisWeek = store.state.now.week_start;
  const weekName = (w) => (w[0].date === thisWeek ? t("schedule.this_week")
    : w[0].date === addDays(thisWeek, 7) ? t("schedule.next_week") : t("schedule.week_of", { date: shortDate(w[0].date) }));
  return html`
  <div class="page schedule">
    ${head}
    <div class="sched-bar">
      <div class="row" style="gap:6px">
        <button class="icon-btn" data-action="schedule-shift" data-weeks="-1" aria-label="${t("schedule.prev")}">${ic("left", "sm")}</button>
        <button class="icon-btn" data-action="schedule-shift" data-weeks="1" aria-label="${t("schedule.next")}">${ic("right", "sm")}</button>
        <span class="muted num" style="font-size:13.5px">${shortDate(weeks[0][0].date)} – ${shortDate(weeks[1][6].date)}</span>
      </div>
      <div class="row" style="gap:8px">
        ${n ? html`<span class="chip warn">${t("schedule.unsaved", { n })}</span><button class="btn btn-ghost sm" data-action="schedule-discard">${t("schedule.discard")}</button>` : ""}
        <button class="btn btn-gold sm" data-action="schedule-save" ${n ? "" : "disabled"}>${ic("check", "sm")}${t("schedule.save_week")}</button>
      </div>
    </div>
    ${weeks.map((w, i) => html`<section class="section">
      <div class="section-head"><h2 class="section-title">${weekName(w)}</h2>
        ${i === 1 ? html`<button class="btn btn-ghost sm" data-action="schedule-copy">${ic("archive", "sm")}${t("schedule.copy_prev")}</button>` : ""}</div>
      <div class="sched-week">${w.map(dayCell)}</div>
    </section>`)}
    <p class="hint" style="margin-top:20px;max-width:75ch">${t("schedule.how", { h: store.state.settings.sleep_target_hours })} ${t("schedule.not_set_hint")}</p>
  </div>`;
}

function dayCell(d) {
  const today = d.date === store.state.now.logical_day;
  const draft = !!store.ui.scheduleDraft?.days[d.date];
  const work = d.type !== "off";
  const editing = store.ui.scheduleTimes === d.date;
  return html`<article class="sched-day${today ? " today" : ""}${draft ? " draft" : ""}${d.is_set ? "" : " unset"} t-${d.type}">
    <div class="sd-head"><span class="sd-wd">${weekdayName(d.date).slice(0, 3)}</span><span class="sd-date num">${shortDate(d.date)}</span></div>
    <div class="sd-types" role="group" aria-label="${weekdayName(d.date)} ${shortDate(d.date)}">
      ${TYPES.map((ty) => html`<button data-action="schedule-type" data-date="${d.date}" data-type="${ty}" aria-pressed="${d.is_set && d.type === ty}">${t(`schedule.types.${ty}`)}</button>`)}
    </div>
    <div class="sd-times">${work
      ? editing
        ? html`<input class="input time" type="time" id="sd-${d.date}-start" value="${d.start}" data-change="schedule-time" data-date="${d.date}" data-edge="start" aria-label="${t("settings.from")}">
               <input class="input time" type="time" id="sd-${d.date}-end" value="${d.end}" data-change="schedule-time" data-date="${d.date}" data-edge="end" aria-label="${t("settings.to")}">
               ${d.custom ? html`<button class="btn btn-ghost sm" data-action="schedule-reset-times" data-date="${d.date}" data-type="${d.type}">${t("schedule.reset_times")}</button>` : ""}`
        : html`<button class="sd-time-btn num" data-action="schedule-edit-times" data-date="${d.date}">${d.start}–${d.end}${d.custom ? html` <span class="chip gold">${t("schedule.own_times")}</span>` : ""}</button>`
      : html`<span class="faint">${d.is_set ? t("schedule.types_long.off") : t("schedule.not_set")}</span>`}</div>
    <div class="sd-night">
      <span class="row" style="gap:5px">${ic("moon", "sm")}${t("schedule.bed", { time: d.bedtime })}</span>
      <span class="${d.short_after ? "short" : ""}">${t("schedule.sleep", { h: fmtHours(d.sleep_after) })}</span>
    </div>
    <div class="sd-prime">${d.prime ? t("schedule.prime", { start: d.prime.start, end: d.prime.end }) : t("schedule.no_prime")}</div>
  </article>`;
}

function fmtHours(h) {
  return Number.isInteger(h) ? String(h) : h.toFixed(1);
}
