// Season: the current season, its unlock calendar, milestones, history (4l).
import { html, raw, t, store, get, shortDate, longDate } from "../core.js";
import { crest } from "../art.js";
import { ic } from "../components.js";

const KIND_ICON = { theme: "sun", timer_ring: "timer", event: "flag", victory: "trophy", border: "shield", finals: "flag", crest_gem: "gem", title: "star" };

export async function loadSeason() {
  const [unlocks, history] = await Promise.all([get("/api/unlocks"), get("/api/season/history")]);
  store.ui.unlocksData = unlocks;
  store.ui.seasonHistory = history;
}

export function renderSeason() {
  const s = store.state;
  const sn = s.season;
  const u = store.ui.unlocksData;
  const h = store.ui.seasonHistory;
  const pct = Math.min(100, (sn.week_number / sn.total_weeks) * 100);
  const top = s.champions.filter((c) => !c.is_vitality && !c.is_benched).sort((a, b) => b.season_lp - a.season_lp)[0];
  return html`
  <div class="page">
    <header class="page-head"><div><h1 class="page-title">${t("season.title")}</h1><p class="page-sub">${t(`season.themes.${sn.theme}`)}</p></div></header>
    <section class="season-hero frame"><div class="frame-in">
      <div class="season-emblem" aria-hidden="true">${raw(crest(top ? top.rank.crest_tier : "Iron", 110))}</div>
      <div>
        <div class="season-name">${t("season.current", { n: sn.number, theme: sn.theme })}</div>
        <div class="muted" style="margin-top:4px">${t("season.dates", { start: longDate(sn.start_date), end: longDate(sn.end_date) })}</div>
        <div class="season-progress" role="img" aria-label="${t("season.week", { week: sn.week_number, total: sn.total_weeks })}">
          <div class="meter" style="height:8px"><i style="width:${pct.toFixed(1)}%;background:var(--accent-2)"></i></div>
          <div class="pace-legend" style="margin-top:8px"><span>${t("season.week", { week: sn.week_number, total: sn.total_weeks })}</span><span>${t("season.days_left", { n: sn.days_left })}</span></div>
        </div>
        <div class="row wrap" style="gap:10px;margin-top:18px">
          <button class="btn btn-gold" data-action="play-recap" data-key="${s.pending_recap || sn.key}">${ic("play", "sm")}${t("season.play_recap")}</button>
          <button class="btn" data-action="play-wrapped" data-year="${sn.year}">${ic("sparkle", "sm")}${t("season.play_wrapped", { year: sn.year })}</button>
        </div>
      </div>
    </div></section>
    ${u ? unlockSection(u) : html`<p class="muted" style="margin-top:24px">${t("common.loading")}…</p>`}
    ${u ? milestoneSection(u) : ""}
    ${h ? historySection(h) : ""}
    <p class="hint" style="margin-top:30px;max-width:70ch">${t("season.reset_note")}</p>
  </div>`;
}

function unlockSection(u) {
  return html`<section class="section">
    <div class="section-head"><h2 class="section-title">${t("season.unlocks")}</h2><span class="section-note">${u.event_badges === 1 ? t("season.event_badges_one") : t("season.event_badges", { n: u.event_badges })}</span></div>
    <div class="timeline">${u.calendar.map((it) => {
      const cls = it.unlocked ? "on" : it.reached ? "wait" : "";
      const status = it.unlocked ? t("season.unlocked") : it.reached ? t("season.needs_win") : t("season.locked", { date: shortDate(it.date) });
      return html`<div class="tl-item ${cls}">
        <span class="tl-node">${ic(it.unlocked ? (KIND_ICON[it.kind] || "gem") : "lock")}</span>
        <span class="tl-week">${t("season.week_short", { n: it.week })}</span>
        <span class="tl-name">${t(`season.items.${it.id}`)}</span>
        <span class="tl-status">${status}</span>
      </div>`;
    })}</div>
    <p class="hint" style="margin-top:14px">${t("season.unlocks_note")}</p>
  </section>`;
}

function milestoneSection(u) {
  return html`<section class="section">
    <div class="section-head"><h2 class="section-title">${t("season.milestones")}</h2><span class="section-note">${t("profile.lifetime", { h: u.lifetime_hours })}</span></div>
    <div class="gems">${u.milestones.map((m) => html`<div class="gem${m.unlocked ? " on" : " locked"}">
      <span class="g-icon">${ic(m.unlocked ? (KIND_ICON[m.kind] || "gem") : "lock", "lg")}</span>
      <div class="g-h">${t(`season.items.${m.id}`)}</div>
      <div class="g-n">${t("season.milestone_hours", { h: m.hours })}</div>
      ${m.unlocked ? "" : html`<div class="meter" style="margin-top:10px"><i style="width:${m.progress_pct}%"></i></div>`}
    </div>`)}</div>
  </section>`;
}

function historySection(h) {
  const past = (h.seasons || []).filter((x) => !x.is_current);
  return html`<section class="section">
    <div class="section-head"><h2 class="section-title">${t("season.history")}</h2></div>
    ${past.length ? html`<div class="ledger">${past.map((x) => html`<div class="season-row">
      <div><div style="font-weight:600">${t("season.current", { n: x.number, theme: x.theme })}</div><div class="faint" style="font-size:12.5px">${x.year}</div></div>
      <div class="row wrap" style="gap:14px">${x.champions.map((c) => html`<span class="row" style="gap:6px;font-size:13px" title="${c.name}">${raw(crest(c.tier, 22))}<span>${c.name}</span><span class="faint">${c.rank}</span></span>`)}</div>
      ${x.has_recap ? html`<button class="btn sm" data-action="play-recap" data-key="${x.key}">${ic("play", "sm")}${t("season.play_recap")}</button>` : html`<span></span>`}
    </div>`)}</div>`
      : html`<p class="muted" style="font-size:14px">${t("season.no_history")}</p>`}
    ${(h.wrapped_years || []).length ? html`<div class="row wrap" style="gap:10px;margin-top:14px">${h.wrapped_years.map((y) => html`<button class="btn sm" data-action="play-wrapped" data-year="${y}">${ic("sparkle", "sm")}${t("season.play_wrapped", { year: y })}</button>`)}</div>` : ""}
  </section>`;
}
