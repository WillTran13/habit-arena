// Schedule: your work shifts, day by day (Revision 3, chunks S1 and S2).
// You edit two weeks as a draft, then save in one click (one undoable action).
// While you edit, the server previews bedtime, sleep, prime hours, and the
// healthy-week check. Suggestions mark rest days and Busy days; they never change a shift.
import { html, t, store, get, post, shortDate, weekdayName, addDays } from "../core.js";
import { ic, busyReason } from "../components.js";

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
        ${n ? html`<span class="chip warn">${(n === 1 ? t("schedule.unsaved_one") : t("schedule.unsaved", { n }))}</span><button class="btn btn-ghost sm" data-action="schedule-discard">${t("schedule.discard")}</button>` : ""}
        <button class="btn btn-gold sm" data-action="schedule-save" ${n ? "" : "disabled"}>${ic("check", "sm")}${t("schedule.save_week")}</button>
      </div>
    </div>
    ${weeks.map((w, i) => html`<section class="section">
      <div class="section-head"><h2 class="section-title">${weekName(w)}</h2>
        ${i === 1 ? html`<button class="btn btn-ghost sm" data-action="schedule-copy">${ic("archive", "sm")}${t("schedule.copy_prev")}</button>` : ""}</div>
      <div class="sched-week">${w.map(dayCell)}</div>
      ${data.health ? healthPanel(data.health[i], { action: "schedule-apply", week: i, blocked: n > 0 }) : ""}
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
    ${busyChip(store.ui.schedule.busy?.[d.date])}
  </article>`;
}

function busyChip(reason) {
  if (reason === undefined) return "";
  return String(reason).toLowerCase() === "rest"
    ? html`<span class="chip good sd-busy">${ic("leaf", "sm")}${t("schedule.rest_chip")}</span>`
    : html`<span class="chip sd-busy">${t("schedule.busy_chip", { reason: busyReason(reason) })}</span>`;
}

export const dayName = (iso) => `${weekdayName(iso).slice(0, 3)} ${shortDate(iso)}`;

// The healthy-week check for one week, with the suggested plan and Apply.
// Used on the Schedule page and in the Weekly Checkup (action names the Apply handler).
export function healthPanel(h, { action, week = 0, blocked = false }) {
  if (!h) return "";
  const title = h.status === "healthy" ? t("schedule.health.healthy")
    : h.status === "planned" ? (h.sleep.nights.length ? t("schedule.health.planned") : t("schedule.health.nothing_left"))
      : h.to_fix === 1 ? t("schedule.health.fix_one") : t("schedule.health.fix_many", { n: h.to_fix });
  const lines = [];
  // Each line: [ok, icon, text]. Sleep lines use the moon, the rest-day line the leaf.
  if (h.sleep.ok) lines.push([true, "moon", t("schedule.health.sleep_ok", { h: h.sleep.target })]);
  for (const n of h.sleep.nights) {
    const state = n.handled ? true : n.past ? "past" : false;
    const tail = n.handled ? t("schedule.health.handled") : n.past ? t("schedule.health.past") : "";
    lines.push([state, "moon", html`${t("schedule.health.short", { day: dayName(n.date), bed: n.bedtime, wake: n.wake, hours: fmtHours(n.hours) })}${tail ? html` <span class="faint">${tail}</span>` : ""}`]);
  }
  if (h.rest.planned.length) lines.push([true, "leaf", t("schedule.health.rest_planned", { days: h.rest.planned.map(dayName).join(", ") })]);
  else if (h.rest.done.length) lines.push([true, "leaf", t("schedule.health.rest_done", { days: h.rest.done.map(dayName).join(", ") })]);
  else lines.push([false, "leaf", t("schedule.health.rest_missing")]);
  const unset = h.unset.length;
  const sug = h.suggestions || [];
  return html`<div class="health ${h.status}" role="status">
    <div class="health-head">${ic(h.status === "fix" ? "info" : "check", "sm")}<span>${title}</span></div>
    <ul class="health-list">${lines.map(([ok, icon, text]) => html`<li class="${ok === "past" ? "note" : ok ? "ok" : "bad"}">${ic(ok === true ? "check" : icon, "sm")}<span>${text}</span></li>`)}
      ${unset ? html`<li class="note">${ic("info", "sm")}<span>${unset === 1 ? t("schedule.health.unset_one") : t("schedule.health.unset_many", { n: unset })}</span></li>` : ""}</ul>
    ${sug.length ? html`<div class="health-plan">
      <div class="row" style="justify-content:space-between;gap:12px;flex-wrap:wrap">
        <span class="label">${t("schedule.health.suggest_title")}</span>
        ${sug.length > 1 ? html`<button class="btn btn-gold sm" data-action="${action}" data-week="${week}" ${blocked ? "disabled" : ""}>${ic("check", "sm")}${t("schedule.health.apply_all")}</button>` : ""}
      </div>
      <p class="hint">${blocked ? t("schedule.health.save_first") : t("schedule.health.suggest_note")}</p>
      ${sug.map((x) => html`<div class="health-sug">${ic(x.kind === "rest" ? "leaf" : "shield", "sm")}<span class="grow">${suggestionText(x)}</span>
        <button class="btn sm" data-action="${action}" data-week="${week}" data-id="${x.id}" ${blocked ? "disabled" : ""}>${t("schedule.health.apply")}</button></div>`)}
    </div>` : ""}
  </div>`;
}

function suggestionText(x) {
  const vars = { day: dayName(x.date), hours: x.hours != null ? fmtHours(x.hours) : "" };
  return x.kind === "rest" ? t(`schedule.health.rest_${x.why}`, vars) : t("schedule.health.busy_short_night", vars);
}

export function fmtHours(h) {
  return Number.isInteger(h) ? String(h) : h.toFixed(1);
}
