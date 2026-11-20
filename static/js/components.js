// Shared UI pieces used by several screens.
import { html, raw, t, store, dueLabel, esc, shortDate } from "./core.js";
import { icon } from "./icons.js";
import { crest, marks, flame } from "./art.js";

export const ic = (name, cls = "") => raw(icon(name, cls));
export const champById = (id) => (store.state?.champions || []).find((c) => c.id === id);
export const activeChampions = () => (store.state?.champions || []).filter((c) => !c.is_vitality && !c.is_benched);

export function champDot(c) {
  return html`<span class="dot" style="--c:${c?.color || c?.champion_color || "#C8AA6E"}"></span>`;
}

export function champChip(c) {
  if (!c) return "";
  return html`<span class="chip"><span class="dot" style="--c:${c.color}"></span>${c.name}</span>`;
}

// Rank line under a crest: "13 LP to the next mark" or "Master ready".
export function rankHint(rank) {
  if (rank.is_master_ready) return t("champion_card.master_ready");
  if (rank.marks_total) return t("champion_card.lp_to_mark", { lp: rank.lp_to_next_mark });
  if (rank.next_name) return t("champion_card.lp_to_next", { lp: rank.lp_to_next, name: rank.next_name });
  return `${rank.lp_above_tier} LP`;
}

export function goalBar(c) {
  const goal = c.weekly.goal || 0;
  const wins = c.weekly.wins || 0;
  if (!goal) return "";
  const n = Math.max(goal, Math.min(wins, goal + 4));
  let cells = "";
  for (let i = 0; i < Math.min(n, 14); i++) cells += `<i class="${i < wins ? "on" : ""}"></i>`;
  return raw(`<div class="goalbar${c.weekly.met ? " met" : ""}" style="--c:${esc(c.color)}" role="img" aria-label="${esc(t("champion_card.this_week", { wins, goal }))}">${cells}</div>`);
}

export function bestText(best) { return best === 1 ? t("board.streak_best_one") : t("board.streak_best", { best }); }
export function streakTip(ws) {
  if (ws.current) return t("champion_card.streak", { n: ws.current });
  return ws.best ? `${t("board.streak_starts")} ${bestText(ws.best)}.` : t("board.streak_starts");
}

// The champion medallion: crest, rank, marks, name, weekly goal, streak, play.
export function medallion(c) {
  const r = c.rank;
  const frozen = c.is_frozen && !c.is_clash;
  const goalLine = c.mode === "normal"
    ? t("champion_card.normal")
    : frozen ? t("champion_card.frozen")
      : c.weekly.met ? t("champion_card.goal_met") : t("champion_card.this_week", { wins: c.weekly.wins, goal: c.weekly.goal });
  const dim = c.is_inactive_10d && !c.is_clash;
  return html`
  <article class="medal${dim ? " dim" : ""}${c.is_clash ? " clash" : ""}" style="--c:${c.color}">
    <div class="frame quiet"><div class="frame-in">
      <span class="accent" aria-hidden="true"></span>
      ${c.is_clash ? html`<span class="chip gold frozen-tag">${ic("sword", "sm")}${t("champion_card.clash")}</span>` : ""}
      ${frozen ? html`<span class="chip hex frozen-tag">${ic("frost", "sm")}${t("champion_card.frozen")}</span>` : ""}
      <div class="medal-crest">
        <a href="#/champion/${c.id}" aria-label="${c.name}: ${r.display_name}">${raw(crest(r.crest_tier, 78))}</a>
        <div class="medal-rank">${r.is_master_ready ? `Diamond I` : r.display_name}</div>
        ${r.marks_total ? raw(marks(r.marks, r.marks_total)) : ""}
        <div class="medal-sub">${dim ? t("champion_card.ready_when") : rankHint(r)}</div>
      </div>
      <div class="medal-name">
        <a href="#/champion/${c.id}">${c.name}</a>
        <span class="role">${t(`champions.roles.${c.role}`)}</span>
      </div>
      <div class="medal-week"><span>${goalLine}</span>${c.placements_left ? html`<span class="chip gold" data-tip="${esc(t("home.placements", { n: c.placements_left }))}">2x</span>` : ""}</div>
      ${c.mode !== "normal" && !frozen ? goalBar(c) : ""}
      <div class="medal-foot">
        <span class="row" style="gap:6px" data-tip="${esc(streakTip(c.weekly_streak))}">${raw(flame(c.weekly_streak.current, 16))}<span class="num">${c.weekly_streak.current}</span></span>
        <span data-tip="${esc(t("profile.lifetime", { h: c.total_hours }))}">M${c.mastery_level}</span>
        <button class="btn sm play-btn" data-action="start-match" data-champion="${c.id}" aria-label="${t("champion_card.play")} ${c.name}">${ic("play", "sm")}${t("champion_card.play")}</button>
      </div>
    </div></div>
  </article>`;
}

// Compact roster row for Today: crest, rank, weekly goal, streak, play.
export function rosterRow(c) {
  const r = c.rank;
  const frozen = c.is_frozen && !c.is_clash;
  const goalLine = c.mode === "normal" ? t("champion_card.normal")
    : frozen ? t("champion_card.frozen")
      : c.weekly.met ? t("champion_card.goal_met") : t("champion_card.this_week", { wins: c.weekly.wins, goal: c.weekly.goal });
  return html`
  <div class="roster-row${c.is_inactive_10d && !c.is_clash ? " dim" : ""}" style="--c:${c.color}">
    <a class="rr-crest" href="#/champion/${c.id}" aria-label="${c.name}: ${r.display_name}">${raw(crest(r.crest_tier, 44))}</a>
    <div class="rr-main">
      <div class="rr-name"><span class="dot" style="--c:${c.color}"></span><a href="#/champion/${c.id}">${c.name}</a>
        ${c.is_clash ? html`<span class="chip gold">${ic("sword", "sm")}${t("champion_card.clash")}</span>` : ""}
        ${frozen ? html`<span class="chip hex">${ic("frost", "sm")}${t("champion_card.frozen")}</span>` : ""}
        ${c.placements_left ? html`<span class="chip gold" data-tip="${esc(t("home.placements", { n: c.placements_left }))}">2x</span>` : ""}</div>
      <div class="rr-rank"><span>${r.display_name}</span>${r.marks_total ? raw(marks(r.marks, r.marks_total)) : ""}<span class="faint">${rankHint(r)}</span></div>
    </div>
    <div class="rr-week">
      <div class="rr-goal">${goalLine}</div>
      ${c.mode !== "normal" && !frozen ? goalBar(c) : ""}
    </div>
    <span class="rr-streak" data-tip="${esc(streakTip(c.weekly_streak))}">${raw(flame(c.weekly_streak.current, 16))}<span class="num">${c.weekly_streak.current}</span></span>
    <button class="btn sm play-btn" data-action="start-match" data-champion="${c.id}" aria-label="${t("champion_card.play")} ${c.name}">${ic("play", "sm")}${t("champion_card.play")}</button>
  </div>`;
}

// One quest row in a ledger list.
export function questRow(q, { today, showChampion = true, allowMain = true } = {}) {
  const due = dueLabel(q.due_date, today);
  const c = champById(q.champion_id);
  return html`
  <div class="ledger-row" data-quest="${q.id}">
    <button class="check" role="checkbox" aria-checked="false" data-action="complete-quest" data-id="${q.id}" aria-label="${t("quests.done")}: ${q.title}">${ic("check", "sm")}</button>
    <div class="grow">
      <div class="l-title">${q.title}</div>
      <div class="l-meta">
        ${showChampion && c ? html`<span class="row" style="gap:6px">${champDot(c)}${c.name}</span>` : ""}
        ${due ? html`<span class="due ${due.cls}">${due.text}</span>` : ""}
        ${q.size === "large" ? html`<span class="faint">${t("quests.large")}</span>` : ""}
        ${q.physical_action ? html`<span class="faint">${q.physical_action}</span>` : ""}
      </div>
    </div>
    <div class="l-actions">
      ${allowMain && !q.is_main_quest ? html`<button class="icon-btn" data-action="make-main" data-id="${q.id}" data-tip="${esc(t("quests.make_main"))}" aria-label="${t("quests.make_main")}">${ic("star", "sm")}</button>` : ""}
      <button class="icon-btn" data-action="edit-quest" data-id="${q.id}" aria-label="${t("common.edit")}" data-tip="${esc(t("common.edit"))}">${ic("edit", "sm")}</button>
      <button class="icon-btn play" data-action="start-match" data-champion="${q.champion_id}" data-task="${q.id}" aria-label="${t("quests.start")}" data-tip="${esc(t("quests.start"))}">${ic("play")}</button>
    </div>
  </div>`;
}

export function paceStatus(pace) {
  const map = { "Ahead": ["good", "ahead", "trend_up"], "On pace": ["", "on_pace", "steady"], "Behind": ["warn", "behind", "trend_down"], "Done": ["good", "done", "check"] };
  const [cls, key, ico] = map[pace.status] || map["On pace"];
  return html`<span class="chip ${cls}">${ic(ico, "sm")}${t(`deadlines.${key}`)}</span>`;
}

export function paceBar(d) {
  const p = Math.min(1, d.pace.progress || 0);
  const e = Math.min(1, d.pace.expected_progress || 0);
  return html`<div class="pace" role="img" aria-label="${t("deadlines.progress", { done: d.matches_done, total: d.estimate_matches })}">
    <i style="width:${(p * 100).toFixed(1)}%"></i><span class="expect" style="left:calc(${(e * 100).toFixed(1)}% - 1px)" data-tip="${esc(t("deadlines.plan_today", { n: d.pace.expected_by_today }))}"></span></div>`;
}

export function paceMessage(pace) {
  if (pace.status === "Done") return t("deadlines.done");
  const n = pace.matches_this_week || 0;
  return n === 0 ? t("deadlines.week_done") : n === 1 ? t("deadlines.week_one") : t("deadlines.week_n", { n });
}

// A Busy day reason: new ones are keys (rest, short_night), old ones are the label text.
export function busyReason(reason) {
  if (!reason) return t("deadlines.busy_title");
  const key = `deadlines.busy_reasons.${reason}`;
  const label = t(key);
  return label === key ? reason : label;
}

// "Workout or run logged", "Reading match: Shipped" — from the action's kind and details.
export function actionLabel(a) {
  if (!a) return "";
  const v = { ...(a.vars || {}) };
  if (a.kind === "care") v.what = t(`care_actions.${v.type || "recall_break_finished"}`);
  if (v.outcome) v.outcome = t(`outcomes.${v.outcome}`);
  if (v.state) v.state = t(`tree.${v.state}`);
  if (v.date) v.date = shortDate(v.date);
  if (a.kind.startsWith("schedule_") && v.type) v.shift = v.type === "unset" ? t("schedule.not_set") : t(`schedule.types.${v.type}`);
  if (v.reason) v.reason = busyReason(v.reason);
  for (const k of ["title", "name", "champion"]) if (v[k] === undefined) v[k] = "";
  const key = a.kind === "schedule_week" && v.n === 1 ? "undo.labels.schedule_week_one" : `undo.labels.${a.kind}`;
  const label = t(key, v);
  return label === key ? t("undo.labels.other") : label;
}

// One line of today's log: time, what happened, and Undo or Redo.
export function actionRow(a) {
  const label = actionLabel(a);
  return html`<div class="log-row${a.undone ? " undone" : ""}">
    <span class="log-time num">${a.time}</span>
    <span class="log-label"><span class="l">${label}</span>${a.device && a.device !== "mac" ? html`<span class="chip">${t("log.iphone")}</span>` : ""}</span>
    ${a.undone
      ? html`<button class="btn btn-ghost sm" data-action="redo-action" data-id="${a.id}" aria-label="${t("common.redo")}: ${label}">${t("common.redo")}</button>`
      : html`<button class="btn btn-ghost sm" data-action="undo-action" data-id="${a.id}" aria-label="${t("common.undo")}: ${label}">${ic("undo", "sm")}${t("common.undo")}</button>`}
  </div>`;
}

export function daysLeftText(n) {
  if (n === 0) return t("deadlines.due_today");
  if (n < 0) return t("deadlines.late", { n: -n });
  return t("deadlines.days_left", { n });
}

export function notice({ kind = "", iconName = "info", title, body = "", actions = "" }) {
  return html`<div class="notice ${kind}">${ic(iconName, "lg")}<div class="grow"><div class="n-title">${title}</div>${body ? html`<div class="n-body">${body}</div>` : ""}</div>${actions}</div>`;
}
