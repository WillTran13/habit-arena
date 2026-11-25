// Deadlines: pace against a plan line, busy days, and Clash (section 4j).
import { html, t, store, esc, shortDate, addDays, weekdayName, longDate } from "../core.js";
import { ic, champById, champDot, paceStatus, paceBar, daysLeftText, notice, paceMessage, busyReason } from "../components.js";

export function renderDeadlines() {
  const s = store.state;
  const open = s.deadlines.filter((d) => !d.is_done);
  const done = s.deadlines.filter((d) => d.is_done);
  return html`
  <div class="page">
    <header class="page-head">
      <div><h1 class="page-title">${t("deadlines.title")}</h1><p class="page-sub">${t("deadlines.subtitle")}</p></div>
      <div class="head-actions"><button class="btn btn-gold" data-action="add-deadline">${ic("plus", "sm")}${t("deadlines.add")}</button></div>
    </header>
    ${clashNotice(s)}
    ${capacityNotice(s)}
    ${open.length ? html`<div>${open.map((d) => card(d, s))}</div>`
      : html`<div class="empty"><div class="e-title">${t("deadlines.empty")}</div></div>`}
    ${busyStrip(s)}
    ${done.length ? html`<section class="section">
      <div class="section-head"><h2 class="section-title">${t("deadlines.done")}</h2></div>
      <div class="ledger">${done.map((d) => html`<div class="ledger-row"><span class="check" aria-checked="true" role="img">${ic("check", "sm")}</span>
        <div class="grow"><div class="l-title">${d.title}</div><div class="l-meta"><span>${d.champion_name}</span><span>${shortDate(d.due_date)}</span></div></div></div>`)}</div>
    </section>` : ""}
  </div>`;
}

function clashNotice(s) {
  if (s.clash) {
    return html`<div style="margin-bottom:22px">${notice({
      kind: "hex", iconName: "sword", title: t("clash.active", { name: s.clash.deadline_title }),
      body: t("clash.active_body", { days: Math.max(0, s.clash.days_left ?? 0) }),
      actions: html`<button class="btn sm btn-gold" data-action="finish-clash" data-id="${s.clash.id}" data-win="1">${t("clash.victory")}</button><button class="btn sm" data-action="finish-clash" data-id="${s.clash.id}" data-win="0">${t("clash.late")}</button>`,
    })}</div>`;
  }
  if (s.recovery && s.recovery.active) {
    return html`<div style="margin-bottom:22px">${notice({ kind: "sage", iconName: "leaf", title: t("clash.recovery", { date: shortDate(s.recovery.end) }) })}</div>`;
  }
  return "";
}

function plannedThisWeek(s) {
  const goals = s.champions.filter((c) => !c.is_vitality && !c.is_benched && c.mode !== "normal" && !c.is_frozen)
    .reduce((n, c) => n + (c.effective_weekly_goal || c.weekly_goal || 0), 0);
  const pace = s.deadlines.filter((d) => !d.is_done).reduce((n, d) => n + (d.pace.matches_this_week || 0), 0);
  return { planned: goals + pace, capacity: Number(s.settings.capacity) || 0 };
}

function capacityNotice(s) {
  const { planned, capacity } = plannedThisWeek(s);
  if (!capacity) return "";
  const over = planned > capacity;
  return html`<div class="cap-line${over ? " over" : ""}" style="margin-bottom:22px">
    ${ic(over ? "info" : "check", "sm")}
    <span><b>${t("deadlines.capacity")}:</b> ${over ? t("deadlines.capacity_over", { planned, capacity }) : t("deadlines.capacity_line", { planned, capacity })}</span>
    <span class="cap-meter" aria-hidden="true"><i style="width:${Math.min(100, (planned / capacity) * 100).toFixed(0)}%"></i></span>
  </div>`;
}

function card(d, s) {
  const c = champById(d.champion_id);
  const p = d.pace;
  const clashBtn = !s.clash && d.clash && d.clash.eligible;
  return html`
  <article class="dl-card frame${p.status === "Behind" ? " behind" : ""}"><div class="frame-in">
    <div class="dl-head">
      <div class="grow">
        <div class="row wrap" style="gap:10px">
          <h2 class="dl-title">${d.title}</h2>${paceStatus(p)}
          ${d.clash && d.clash.suggested && !s.clash ? html`<span class="chip warn">${t("clash.suggest")}</span>` : ""}
        </div>
        <div class="row wrap" style="gap:14px;margin-top:6px;font-size:13px;color:var(--slate)">
          ${c ? html`<span class="row" style="gap:6px">${champDot(c)}${c.name}</span>` : ""}
          <span>${t("common.due", { date: `${weekdayName(d.due_date).slice(0, 3)}, ${longDate(d.due_date)}` })}</span>
          <span class="${p.days_remaining <= 2 ? "gold" : ""}">${daysLeftText(p.days_remaining)}</span>
        </div>
      </div>
      <div class="dl-num"><span class="big num">${d.matches_done}</span><span class="faint">/ ${d.estimate_matches}</span><div class="faint" style="font-size:12px">${t("common.matches")}</div></div>
    </div>
    ${paceBar(d)}
    <div class="pace-legend"><span>${paceMessage(p)}</span><span>${t("deadlines.plan_done", { date: shortDate(p.plan_end) })}</span></div>
    ${d.next_action ? html`<p class="hero-step" style="margin-top:12px">${ic("steps", "sm")}<span><b>${t("deadlines.next_action")}:</b> ${d.next_action}</span></p>` : ""}
    <div class="row wrap" style="gap:10px;margin-top:16px">
      <button class="btn btn-gold sm" data-action="start-match" data-champion="${d.champion_id}" data-deadline="${d.id}">${ic("play", "sm")}${t("deadlines.start")}</button>
      <button class="btn sm" data-action="complete-deadline" data-id="${d.id}">${ic("check", "sm")}${t("deadlines.complete")}</button>
      ${clashBtn ? html`<button class="btn sm btn-hex" data-action="start-clash" data-id="${d.id}" data-tip="${esc(t("clash.what"))}">${ic("sword", "sm")}${t("clash.start")}</button>` : ""}
    </div>
  </div></article>`;
}

function busyStrip(s) {
  const today = s.now.logical_day;
  const detail = new Map((s.busy_days_detail || []).map((b) => [b.date, b.reason]));
  const days = Array.from({ length: 14 }, (_, i) => addDays(today, i));
  return html`<section class="section">
    <div class="section-head"><h2 class="section-title">${t("deadlines.busy_title")}</h2><span class="section-note">${t("deadlines.busy_hint")}</span></div>
    <div class="busy-strip">${days.map((d) => {
      const busy = s.busy_days.includes(d);
      const wd = weekdayName(d);
      const cls = [busy ? "busy" : "", d === today ? "today" : "", wd === "Saturday" || wd === "Sunday" ? "weekend" : ""].join(" ");
      const tip = busy ? `${shortDate(d)}: ${busyReason(detail.get(d))}` : shortDate(d);
      return html`<button class="busy-day ${cls}" data-action="toggle-busy" data-date="${d}" aria-pressed="${busy}" data-tip="${esc(tip)}">
        <span>${wd.slice(0, 3)}</span><b>${Number(d.slice(8, 10))}</b>${busy ? html`<span class="busy-tag">${detail.get(d) ? busyReason(detail.get(d)).slice(0, 11) : ""}</span>` : ""}</button>`;
    })}</div>
  </section>`;
}
