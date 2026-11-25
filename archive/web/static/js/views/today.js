// Today: the task ledger first, the game board beside it (section 4e).
import { html, raw, t, store, esc, hours, longDate, weekdayName, shortDate } from "../core.js";
import { crest, flame, shieldPips, marks } from "../art.js";
import { ic, rosterRow, questRow, champById, champDot, notice, paceStatus, activeChampions, daysLeftText, streakTip, bestText, paceMessage, actionRow } from "../components.js";
import { fmtHours } from "./schedule.js";
import { teaserCard } from "./season.js";
import { seen } from "../campaign.js";
import { emberGem } from "../gem.js";

const CARE = [
  ["workout_or_run", "run"], ["meal_outside_people", "people"], ["sleep_in_window", "moon"],
  ["planned_rest_day", "leaf"], ["recall_break_finished", "coffee"],
];

export function renderToday() {
  const s = store.state;
  const today = s.now.logical_day;
  const champs = activeChampions();
  const local = new Date(s.now.local);
  const greetingDate = t("home.date_line", { weekday: weekdayName(today), date: longDate(today) });
  return html`
  <div class="page">
    <header class="page-head">
      <div>
        <h1 class="page-title">${t("home.title")}</h1>
        <p class="page-sub">${greetingDate}</p>
        ${dayLine(s)}
        ${whisperLine(s)}
      </div>
      <div class="head-actions">
        <button class="btn" data-action="open-capture">${ic("plus", "sm")}${t("nav.capture")}<kbd>⌘K</kbd></button>
      </div>
    </header>
    <div class="today-grid">
      <div class="today-main">
        ${s.campaign?.teaser ? teaserCard(s.campaign.teaser, { compact: true }) : ""}
        ${notices(s)}
        ${s.pinned_checkup ? pinnedPlan(s.pinned_checkup) : ""}
        ${champs.length ? hero(s) : emptyHero()}
        ${champs.length ? upNext(s) : ""}
        ${champs.length ? shutdown(s, local) : ""}
        ${champs.length ? roster(s, champs) : ""}
      </div>
      <aside class="board" aria-label="${t("board.weekly_streak")}">
        <div class="frame quiet"><div class="frame-in">
          ${streakSection(s)}
          ${balanceSection(s)}
          ${vitalitySection(s)}
          ${focusSection(s)}
          ${deadlineSection(s)}
          ${logSection(s)}
        </div></div>
      </aside>
    </div>
  </div>`;
}

// Today's shift and tonight's bedtime, from the Schedule.
function dayLine(s) {
  const d = s.schedule.today;
  const work = d.type !== "off";
  const shift = d.is_set
    ? (work ? t("home.shift_times", { shift: t(`schedule.types_long.${d.type}`), start: d.start, end: d.end }) : t("schedule.types_long.off"))
    : t("schedule.today_unset");
  return html`<p class="day-line">${ic(work ? "briefcase" : "leaf", "sm")}<span>${t("schedule.today_line", { shift, bed: d.bedtime, wake: d.next_wake })}</span>
    <a href="#/schedule" class="${d.is_set ? "faint" : ""}">${d.is_set ? t("common.edit") : t("schedule.set_link")}</a></p>`;
}

// The campaign's line of the week, under the day line.
function whisperLine(s) {
  const cur = s.campaign?.current;
  if (!cur?.whisper) return "";
  return html`<p class="whisper-line small">${ic("pen", "sm")}<span>${cur.whisper}</span><a href="#/season/story" class="faint">${cur.name}</a></p>`;
}

// A chapter that opened and has not been read here yet.
function chapterNotice(s) {
  const cur = s.campaign?.current;
  if (!cur) return [];
  const ch = [...cur.chapters].reverse().find((c) => !seen.isRead(cur.key, c.n));
  if (!ch) return [];
  return [notice({ kind: "lore", iconName: "book", title: t("campaign.chapter_new", { title: ch.title }), body: cur.name,
    actions: html`<button class="btn sm btn-gold" data-action="open-chapter" data-key="${cur.key}" data-n="${ch.n}">${t("campaign.chapter_read")}</button>` })];
}

// From the Schedule: a rest day today, a short night tonight, and next week's check.
function scheduleNotices(s) {
  const out = [];
  const sc = s.schedule;
  if (sc.today_rest) {
    const logged = (s.today_actions || []).some((a) => a.kind === "care" && !a.undone && a.vars?.type === "planned_rest_day");
    out.push(notice({ kind: "sage", iconName: "leaf", title: t("schedule.notice.rest_title"), body: t("schedule.notice.rest_body"),
      actions: logged ? "" : html`<button class="btn sm" data-action="log-care" data-type="planned_rest_day">${t("schedule.notice.rest_log", { cp: store.rules ? store.rules.care_points.planned_rest_day : 10 })}</button>` }));
  }
  const d = sc.today;
  if (d.short_after) {
    out.push(notice({ kind: "amber", iconName: "moon", title: t("schedule.notice.short_title", { h: fmtHours(d.sleep_after) }),
      body: t("schedule.notice.short_body", { bed: d.bedtime, wake: d.next_wake, guard: store.rules ? store.rules.limits.bedtime_cutoff_hours : 1 }) }));
  }
  const next = sc.health?.next_week;
  if (next && next.days_set > 0 && next.to_fix > 0 && !s.is_checkup_ready) {
    out.push(notice({ iconName: "calendar", title: next.to_fix === 1 ? t("schedule.notice.next_fix_one") : t("schedule.notice.next_fix_many", { n: next.to_fix }),
      actions: html`<a class="btn sm" href="#/schedule">${t("schedule.notice.open")}</a>` }));
  }
  return out;
}

// Time Machine reminder (Revision 6, D3): only when you turned it on and the last backup is old.
// Quiet on purpose: no alert, no guilt; Done, a week's snooze, or off.
function backupNotice(b) {
  const since = b.at_stake.since ? shortDate(b.at_stake.since) : "";
  const body = b.last_backup
    ? t("backup.body", { days: b.days_since, matches: b.at_stake.matches, since })
    : t("backup.body_never", { matches: b.at_stake.matches, since });
  const reward = b.reward ? html`<span class="chip ember-chip">${raw(emberGem(14))}${t("backup.reward", { n: b.reward })}</span>` : "";
  return notice({ iconName: "archive", title: html`${b.last_backup ? t("backup.title") : t("backup.title_never")} ${reward}`, body,
    actions: html`<div class="row" style="gap:6px;flex-wrap:wrap;justify-content:flex-end">
      <button class="btn btn-gold sm" data-action="backup-done">${ic("check", "sm")}${t("backup.done")}</button>
      <button class="btn btn-ghost sm" data-action="backup-later">${t("backup.later")}</button>
      <button class="btn btn-ghost sm" data-action="backup-off">${t("backup.off")}</button></div>` });
}

function notices(s) {
  const out = [];
  if (s.clash) {
    out.push(notice({ kind: "hex", iconName: "sword", title: t("clash.active", { name: s.clash.deadline_title }),
      body: t("clash.active_body", { days: Math.max(0, s.clash.days_left ?? 0) }),
      actions: html`<a class="btn sm" href="#/deadlines">${t("nav.deadlines")}</a>` }));
  } else if (s.recovery && s.recovery.active) {
    out.push(notice({ kind: "sage", iconName: "leaf", title: t("clash.recovery", { date: shortDate(s.recovery.end) }) }));
  }
  out.push(...chapterNotice(s));
  out.push(...scheduleNotices(s));
  if (s.pending_recap) {
    out.push(notice({ iconName: "trophy", title: t("season.pending"),
      actions: html`<button class="btn sm" data-action="play-recap" data-key="${s.pending_recap}">${t("season.play_recap")}</button>` }));
  }
  if (s.is_checkup_ready) {
    out.push(notice({ iconName: "calendar", title: t("checkup_card.ready"), body: t("checkup_card.ready_body"),
      actions: html`<button class="btn sm" data-action="open-checkup">${t("checkup_card.open")}</button>` }));
  }
  if (s.balance.overload_warning) {
    out.push(notice({ kind: "amber", iconName: "leaf", title: t("overload.title"), body: t("overload.body"),
      actions: html`<button class="btn sm" data-action="accept-rest">${t("overload.accept")}</button><button class="btn sm btn-ghost" data-action="dismiss-overload">${t("overload.dismiss")}</button>` }));
  }
  if (s.season.is_finals) {
    out.push(notice({ iconName: "flag", title: t("home.finals", { days: s.season.days_left, n: s.season.number }) }));
  }
  if (s.backup_reminder?.due) out.push(backupNotice(s.backup_reminder));
  const month = Number(s.now.logical_day.slice(5, 7));
  if (month === 1 && s.settings.year_goal) {
    out.push(notice({ iconName: "target", title: t("home.year_goal"), body: s.settings.year_goal }));
  }
  if (!out.length) return "";
  return html`<div style="margin-bottom:22px">${out}</div>`;
}

function pinnedPlan(p) {
  return html`
  <section class="frame quiet" style="margin-bottom:22px" aria-label="${t("checkup_card.plan_title")}"><div class="frame-in" style="padding:16px 20px">
    <div class="row" style="justify-content:space-between">
      <span class="hero-kicker">${p.is_next_week ? t("checkup_card.plan_next") : t("checkup_card.plan_title")}</span>
      <span class="faint" style="font-size:12.5px">${shortDate(p.plan_week)}</span>
    </div>
    <div class="row wrap" style="margin-top:10px;gap:18px;font-size:13.5px">
      ${p.change_note ? html`<span><span class="faint">${t("checkup_card.change")}:</span> ${p.change_note}</span>` : ""}
      ${p.main_quest_title ? html`<span><span class="faint">${t("checkup_card.main")}:</span> ${p.main_quest_title}</span>` : ""}
    </div>
    ${p.goals && p.goals.length ? html`<div class="chips" style="margin-top:10px">${p.goals.filter((g) => g.name).map((g) => html`<span class="chip">${g.name}: ${g.mode === "bench" ? t("checkup.mode_bench") : g.mode === "normal" ? t("champion_form.normal") : g.weekly_goal}</span>`)}</div>` : ""}
  </div></section>`;
}

function emptyHero() {
  return html`
  <section class="hero frame"><div class="frame-in">
    ${raw(heroDeco())}
    <div class="hero-kicker">${t("home.empty_action")}</div>
    <h2 class="hero-title" style="margin-top:10px">${t("home.empty_title")}</h2>
    <p class="hero-step" style="margin-top:10px">${t("home.empty_body")}</p>
    <div class="hero-actions"><button class="btn btn-gold lg" data-action="create-champion">${ic("plus", "sm")}${t("home.empty_action")}</button></div>
  </div></section>`;
}

function heroDeco() {
  // A quiet stepped sunburst in the corner of the Main Quest frame.
  let rays = "";
  for (let i = 0; i < 13; i++) {
    const a = Math.PI * (0.5 + i / 12) ;
    rays += `<line x1="150" y1="150" x2="${(150 + Math.cos(a) * 150).toFixed(1)}" y2="${(150 + Math.sin(a) * 150).toFixed(1)}"/>`;
  }
  return `<svg class="hero-deco" viewBox="0 0 300 300" aria-hidden="true"><g stroke="rgba(200,170,110,.13)" stroke-width="1">${rays}</g><g fill="none" stroke="rgba(200,170,110,.12)"><circle cx="150" cy="150" r="60"/><circle cx="150" cy="150" r="96"/><circle cx="150" cy="150" r="132"/></g></svg>`;
}

function hero(s) {
  const q = s.main_quest || s.today_quests.find((x) => !x.is_main_quest) || null;
  const isMain = !!(q && q.is_main_quest);
  const champs = activeChampions();
  const champ = q ? champById(q.champion_id) : champs[0];
  const step = (q && q.physical_action) || s.last_shutdown_note || "";
  const fromNote = !(q && q.physical_action) && !!s.last_shutdown_note;
  const prime = s.is_prime_hours;
  const lines = [];
  if (s.schedule.today_rest) lines.push(t("schedule.notice.rest_hero"));
  else if (s.today_is_busy) lines.push(t("home.busy_today"));
  if (s.focus.limit_reached) lines.push(t("home.focus_limit", { hours: s.focus.daily_limit_hours }));
  else if (s.in_sleep_window) lines.push(t("home.sleep_window"));
  return html`
  <section class="hero frame" aria-label="${t("home.main_quest")}"><div class="frame-in">
    ${raw(heroDeco())}
    <div class="hero-top">
      <span class="hero-kicker">${q ? (isMain ? t("home.main_quest") : t("home.up_next")) : t("home.main_quest")}</span>
      ${champ ? html`<span class="chip">${champDot(champ)}${champ.name}</span>` : ""}
      ${champ && champ.placements_left ? html`<span class="chip gold">${t("home.placements", { n: champ.placements_left })}</span>` : ""}
    </div>
    ${q ? html`<h2 class="hero-title">${q.title}</h2>` : html`<h2 class="hero-title">${t("home.no_quests")}</h2>`}
    ${q || step ? html`<p class="hero-step">${ic("steps", "sm")}<span>${step
      ? html`<b>${t("home.first_step")}:</b> ${step}${fromNote ? html` <span class="faint">(${t("home.landing_from").toLowerCase()})</span>` : ""}`
      : t("home.no_first_step")}</span></p>` : ""}
    ${lines.map((l) => html`<p class="hero-step">${ic("info", "sm")}<span>${l}</span></p>`)}
    <div class="hero-actions">
      ${champ ? html`<button class="btn btn-gold lg${prime ? " prime" : ""}" data-action="start-match" data-champion="${champ.id}" ${q ? html`data-task="${q.id}"` : ""}>${ic("play", "sm")}${t("home.start_match")}<kbd>Space</kbd></button>` : ""}
      ${q ? html`<button class="btn lg" data-action="complete-quest" data-id="${q.id}">${ic("check", "sm")}${t("common.done")}</button>` : html`<button class="btn lg" data-action="add-quest">${ic("plus", "sm")}${t("home.add_quest")}</button>`}
      ${q && !isMain ? html`<button class="btn btn-ghost lg" data-action="make-main" data-id="${q.id}">${ic("star", "sm")}${t("home.pick_main")}</button>` : ""}
      ${q ? html`<button class="icon-btn" data-action="edit-quest" data-id="${q.id}" aria-label="${t("common.edit")}">${ic("edit")}</button>` : ""}
      ${prime && s.prime ? html`<span class="prime-note">${ic("bolt", "sm")}${t("home.prime_now", { end: s.prime.end })}</span>` : ""}
    </div>
  </div></section>`;
}

function upNext(s) {
  const today = s.now.logical_day;
  const main = s.main_quest;
  const heroQuest = main || s.today_quests.find((x) => !x.is_main_quest);
  const showAll = store.ui.showAllQuests;
  let list = s.open_tasks.filter((q) => !heroQuest || q.id !== heroQuest.id);
  const total = list.length;
  if (s.low_decision_mode) list = [];
  else if (!showAll) list = list.slice(0, 3);
  return html`
  <section class="section">
    <div class="section-head">
      <h2 class="section-title">${t("home.up_next")}</h2>
      <div class="row" style="gap:6px">
        <button class="btn btn-ghost sm" data-action="toggle-low-decision" aria-pressed="${s.low_decision_mode}" data-tip="${esc(t("settings.low_decision_hint"))}">${s.low_decision_mode ? ic("check", "sm") : ""}${t("home.low_decision")}</button>
        <button class="btn sm" data-action="add-quest">${ic("plus", "sm")}${t("home.add_quest")}<kbd>N</kbd></button>
      </div>
    </div>
    ${s.low_decision_mode ? html`<p class="muted" style="font-size:13.5px">${t("home.low_decision_on")}</p>` : list.length
      ? html`<div class="ledger">${list.map((q) => questRow(q, { today }))}</div>`
      : html`<p class="muted" style="font-size:14px">${heroQuest ? "" : t("home.no_quests")}</p>`}
    ${!s.low_decision_mode && total > 3 ? html`<button class="btn btn-ghost sm" style="margin-top:8px" data-action="toggle-all-quests">${showAll ? t("common.hide") : t("home.show_all_quests", { n: total })}</button>` : ""}
  </section>`;
}

function shutdown(s, local) {
  const hour = local.getHours();
  if (s.shutdown_done_today || (hour < 17 && hour >= 4)) return "";
  return html`
  <section class="section">
    <form class="notice" data-submit="shutdown" autocomplete="off">
      ${ic("moon", "lg")}
      <div class="grow">
        <label class="n-title" for="shutdown-input">${t("home.shutdown_prompt")} <span class="faint" style="font-weight:400;font-size:12.5px">${t("home.shutdown_cp", { cp: store.rules ? store.rules.care_points.shutdown_note : 5, time: s.bedtime })}</span></label>
        <input id="shutdown-input" class="input" name="note" maxlength="200" placeholder="${t("quests.first_step_hint")}" style="margin-top:8px">
      </div>
      <button class="btn" type="submit">${t("common.save")}</button>
    </form>
  </section>`;
}

function roster(s, champs) {
  return html`
  <section class="section">
    <div class="section-head">
      <h2 class="section-title">${t("home.champions")}</h2>
      <div class="row" style="gap:10px">
        <span class="section-note">${t("champions.subtitle", { active: s.active_champions_count, max: s.max_active_champions })}</span>
        <button class="btn sm" data-action="create-champion">${ic("plus", "sm")}${t("champions.create")}</button>
      </div>
    </div>
    <div class="roster-list">${champs.map(rosterRow)}</div>
  </section>`;
}

function weekDots(hist) {
  if (!hist || !hist.length) return "";
  return html`<div class="weekdots" role="img" aria-label="${t("board.history_label", { n: hist.length })}">${hist.map((w) => {
    const cls = w.open ? (w.met ? "met" : "open") : w.frozen ? "frozen" : w.met ? "met" : "";
    const status = w.met ? "board.week_met" : w.open ? "board.week_open" : w.frozen ? "board.week_frozen" : "board.week_missed";
    return html`<i class="weekdot ${cls}" data-tip="${esc(t("board.week_tip", { date: shortDate(w.week_start), status: t(status) }))}"></i>`;
  })}</div>`;
}

function streakSection(s) {
  const ws = s.weekly_streak, ds = s.daily_streak;
  return html`
  <section class="board-sec">
    <div class="board-label"><span>${t("board.weekly_streak")}</span><a class="help-dot" href="#/codex/streaks-shields" aria-label="${t("common.help")}">?</a></div>
    <div class="streak-big">
      ${raw(flame(ws.current, 30))}
      <div><span class="streak-num">${ws.current}</span> <span class="streak-unit">${ws.current === 1 ? t("common.week") : t("common.weeks")}</span></div>
    </div>
    <div class="streak-best">${ws.current === 0 ? streakTip(ws) : bestText(ws.best)}</div>
    <div style="margin-top:12px">${weekDots(s.weekly_history)}</div>
    <div class="divider" style="margin:16px 0 12px"></div>
    <div class="mini-row"><span class="muted">${t("board.daily_streak")}</span><span class="mini-val">${ds.current} ${ds.current === 1 ? t("common.day") : t("common.days")}</span></div>
    <div class="mini-row"><span class="muted">${t("board.shields")} <span class="help-dot" data-tip="${esc(t("board.shields_help"))}">?</span></span>${raw(shieldPips(ds.shields_available, 3))}</div>
  </section>`;
}

function balanceSection(s) {
  const b = s.balance;
  const total = b.weekly_lp + b.weekly_cp;
  const lpPct = total ? (b.weekly_lp / total) * 100 : 70;
  return html`
  <section class="board-sec">
    <div class="board-label"><span>${t("board.balance")}</span>${b.is_balanced_week ? html`<span class="chip good">${ic("check", "sm")}${t("board.balanced")}</span>` : html`<span class="faint num">${total ? t("board.balance_value", { cp: Math.round(b.cp_percent) }) : ""}</span>`}</div>
    <div class="balance-wrap" data-tip="${esc(t("board.balance_target", { target: b.target_cp_percent, min: b.balanced_min_percent }))}">
      <div class="balance-bar" role="img" aria-label="${t("board.pursuit", { lp: b.weekly_lp })}, ${t("board.care", { cp: b.weekly_cp })}">
        ${total ? html`<i class="lp" style="width:${lpPct.toFixed(1)}%"></i><i class="cp" style="flex:1"></i>` : ""}
      </div>
      <span class="balance-target" style="left:${100 - b.target_cp_percent}%"></span>
    </div>
    <div class="balance-legend"><span class="num">${t("board.pursuit", { lp: b.weekly_lp })}</span><span class="num">${t("board.care", { cp: b.weekly_cp })}</span></div>
  </section>`;
}

function vitalitySection(s) {
  const v = s.champions.find((c) => c.is_vitality);
  if (!v) return "";
  const cap = s.balance.daily_cp_cap;
  return html`
  <section class="board-sec">
    <div class="board-label">
      <a href="#/champion/vitality" class="row" style="gap:8px;color:var(--slate)">${raw(crest(v.rank.crest_tier, 22))}<span>${t("vitality.title")}</span></a>
      <span class="num faint">${t("vitality.today", { cp: s.balance.today_cp, cap })}</span>
    </div>
    <div class="meter sage" style="margin-bottom:10px"><i style="width:${Math.min(100, (s.balance.today_cp / cap) * 100)}%"></i></div>
    ${s.recovery && s.recovery.active ? html`<p class="hint" style="margin-bottom:6px">${t("vitality.recovery", { date: shortDate(s.recovery.end) })}</p>` : ""}
    <div class="care-list">
      ${CARE.map(([key, ico]) => html`<button class="care-btn" data-action="log-care" data-type="${key}">${ic(ico, "sm")}<span>${t(`care_actions.${key}`)}</span><span class="pts">+${store.rules ? store.rules.care_points[key] : ""}</span></button>`)}
    </div>
  </section>`;
}

function focusSection(s) {
  const f = s.focus;
  if (!f.today_minutes) return "";
  return html`
  <section class="board-sec">
    <div class="mini-row"><span class="muted">${t("board.focus_today")}</span><span class="mini-val">${t("board.focus_value", { used: hours(f.today_minutes), limit: f.daily_limit_hours })}</span></div>
    <div class="meter${f.limit_reached ? "" : ""}" style="margin-top:10px"><i style="width:${Math.min(100, (f.today_minutes / f.daily_limit_minutes) * 100)}%"></i></div>
  </section>`;
}

function deadlineSection(s) {
  const open = (s.deadlines || []).filter((d) => !d.is_done).slice(0, 2);
  if (!open.length) return "";
  return html`
  <section class="board-sec">
    <div class="board-label"><span>${t("nav.deadlines")}</span><a href="#/deadlines" class="faint" style="font-size:12.5px">${t("common.show_all")}</a></div>
    ${open.map((d) => html`<div class="dl-mini">
      <div class="row" style="justify-content:space-between"><span class="t">${d.title}</span>${paceStatus(d.pace)}</div>
      <div class="s">${daysLeftText(d.pace.days_remaining)}. ${paceMessage(d.pace)}</div>
    </div>`)}
  </section>`;
}

function logSection(s) {
  const list = s.today_actions || [];
  const shown = list.slice(0, 5);
  return html`
  <section class="board-sec" aria-label="${t("log.title")}">
    <div class="board-label"><span>${t("log.title")}</span>
      ${list.length > 5 ? html`<button class="btn btn-ghost sm" data-action="open-log">${t("log.all", { n: list.length })}</button>` : html`<span class="faint" style="font-weight:400"><kbd>⌘Z</kbd></span>`}</div>
    ${shown.length ? html`<div class="log-list">${shown.map(actionRow)}</div>` : html`<p class="hint">${t("log.empty")}</p>`}
  </section>`;
}
