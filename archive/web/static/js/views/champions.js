// Champions roster and one Champion's profile (sections 4d, 4h).
import { html, raw, t, store, esc, get, shortDate, addDays, hours } from "../core.js";
import { crest, marks, flame } from "../art.js";
import { ic, medallion, questRow, champById, champDot, rankHint, goalBar, paceStatus, paceBar, daysLeftText } from "../components.js";
import { bars, heatmap, split } from "../charts.js";

const SOURCE_COLORS = {
  match: "#C8AA6E", weekly_goal: "#E9D5A4", balanced_week: "#8FB89A", node: "#3987E5",
  clash_victory: "#D95926", season_carry: "#7C8296", care: "#8FB89A",
};

// ── Roster ──────────────────────────────────────────────────────────────
export function renderChampions() {
  const s = store.state;
  const active = s.champions.filter((c) => !c.is_vitality && !c.is_benched);
  const bench = s.champions.filter((c) => !c.is_vitality && c.is_benched);
  const vit = s.champions.find((c) => c.is_vitality);
  return html`
  <div class="page">
    <header class="page-head">
      <div><h1 class="page-title">${t("champions.title")}</h1>
      <p class="page-sub">${t("champions.subtitle", { active: s.active_champions_count, max: s.max_active_champions })}</p></div>
      <div class="head-actions"><button class="btn btn-gold" data-action="create-champion">${ic("plus", "sm")}${t("champions.create")}</button></div>
    </header>
    ${active.length ? html`<div class="roster">${active.map(medallion)}</div>`
      : html`<div class="empty"><div class="e-title">${t("home.empty_title")}</div><p>${t("home.empty_body")}</p></div>`}
    ${vit ? vitalityRow(vit, s) : ""}
    <section class="section">
      <div class="section-head"><h2 class="section-title">${t("champions.bench_title")}</h2></div>
      ${bench.length ? html`<div class="ledger">${bench.map(benchRow)}</div>` : html`<p class="muted" style="font-size:14px">${t("champions.bench_empty")}</p>`}
    </section>
  </div>`;
}

function vitalityRow(v, s) {
  const cap = s.balance.daily_cp_cap;
  return html`
  <section class="section">
    <a class="vit-row" href="#/champion/vitality">
      ${raw(crest(v.rank.crest_tier, 54))}
      <div class="grow">
        <div class="row" style="gap:10px"><span class="vit-name">${t("vitality.title")}</span><span class="chip good">${v.rank.display_name}</span></div>
        <div class="muted" style="font-size:13px;margin-top:4px">${t("glossary.vitality.tooltip")}</div>
      </div>
      <div class="vit-stats">
        <div><div class="stat-label">${t("vitality.subtitle")}</div><div class="mini-val">${t("vitality.today", { cp: s.balance.today_cp, cap })}</div></div>
        <div><div class="stat-label">${t("board.daily_streak")}</div><div class="mini-val">${v.daily_streak ? v.daily_streak.current : 0} ${t("common.days")}</div></div>
      </div>
      ${ic("right", "sm")}
    </a>
  </section>`;
}

function benchRow(c) {
  return html`<div class="ledger-row">
    ${raw(crest(c.rank.crest_tier, 30))}
    <div class="grow"><div class="l-title"><a href="#/champion/${c.id}" style="color:inherit">${c.name}</a></div>
      <div class="l-meta"><span>${c.rank.display_name}</span><span>${t(`champions.roles.${c.role}`)}</span><span>${t("profile.lifetime", { h: c.total_hours })}</span></div></div>
    <div class="row" style="gap:6px">
      <button class="btn sm" data-action="activate-champion" data-id="${c.id}">${t("champions.activate")}</button>
      <button class="icon-btn" data-action="edit-champion" data-id="${c.id}" aria-label="${t("common.edit")}">${ic("edit", "sm")}</button>
    </div></div>`;
}

// ── Profile ─────────────────────────────────────────────────────────────
export async function loadProfile(params) {
  if (!params.id) return;
  store.ui.profile = await get(`/api/champions/${encodeURIComponent(params.id)}`);
  store.ui.profileId = params.id;
}

export function renderProfile(params) {
  const p = store.ui.profileId === params.id ? store.ui.profile : null;
  const live = champById(params.id);
  if (!p && !live) return html`<div class="page"><p class="muted">${t("common.loading")}…</p></div>`;
  const c = live || p.champion;
  const isVit = c.is_vitality;
  return html`
  <div class="page profile" style="--c:${c.color}">
    <a class="back-link" href="#/champions">${ic("left", "sm")}${t("champions.title")}</a>
    ${profileTop(c, p)}
    ${p ? html`
      ${isVit ? vitalityBody(c, p) : html`
        ${treeSection(c)}
        ${questSection(c, p)}
        ${p.deadlines && p.deadlines.length ? deadlineSection(p) : ""}
        <section class="section two-col">
          <div>${chartHead(t("profile.bars"))}${bars(p.weekly_bars.map((b, i, arr) => ({ label: b.label, value: b.hours, highlight: i === arr.length - 1, tip: `${esc(t("stats.week_of", { date: b.label }))}: <b>${b.hours} h</b>` })), { height: 170, unit: "h", label: t("profile.bars") })}</div>
          <div>${chartHead(t("profile.heatmap"))}<div style="margin-top:14px">${raw(heatmap(p.heatmap, { label: t("profile.heatmap") }))}</div></div>
        </section>
        ${historySection(p)}
        <section class="section two-col">
          ${blockerSection(p)}
          ${seasonSection(p)}
        </section>
        ${masterySection(c, p)}`}
    ` : html`<p class="muted" style="margin-top:30px">${t("common.loading")}…</p>`}
  </div>`;
}

function chartHead(title, sub = "") {
  return html`<div class="chart-title">${title}</div>${sub ? html`<div class="chart-sub">${sub}</div>` : ""}`;
}

function profileTop(c, p) {
  const r = c.rank;
  const best = c.best_rank || (p && p.champion.best_rank);
  const isVit = c.is_vitality;
  const ws = c.weekly_streak;
  return html`
  <section class="profile-top">
    <div class="profile-crest frame"><div class="frame-in">
      <span class="accent" aria-hidden="true"></span>
      ${raw(crest(r.crest_tier, 150))}
      <div class="rank-name">${r.display_name}</div>
      ${r.marks_total ? raw(marks(r.marks, r.marks_total, { large: true })) : ""}
      <div class="muted" style="font-size:13px">${isVit && r.marks_total ? t("champion_card.cp_to_mark", { cp: r.lp_to_next_mark }) : rankHint(r)}</div>
      <div class="divider" style="width:100%;margin:8px 0"></div>
      <div class="faint" style="font-size:12.5px">${isVit ? t("profile.season_cp", { cp: c.season_lp }) : t("profile.season_lp", { lp: c.season_lp })}${c.carry_lp ? html`<br>${t("profile.carry", { lp: c.carry_lp })}` : ""}${best && best.display_name ? html`<br>${t("profile.best", { rank: best.display_name })}` : ""}</div>
    </div></div>
    <div>
      <div class="row wrap" style="gap:12px;align-items:center">
        <span class="profile-icon">${ic(c.icon || "shield", "lg")}</span>
        <h1 class="page-title">${isVit ? t("vitality.title") : c.name}</h1>
        <span class="chip">${t(`champions.roles.${c.role}`)}</span>
        ${c.mode === "normal" ? html`<span class="chip">${t("champion_form.normal")}</span>` : ""}
        ${c.is_benched ? html`<span class="chip">${t("champion_card.benched")}</span>` : ""}
        ${c.is_clash ? html`<span class="chip gold">${ic("sword", "sm")}${t("champion_card.clash")}</span>` : ""}
        ${c.is_frozen && !c.is_clash ? html`<span class="chip hex">${ic("frost", "sm")}${t("champion_card.frozen")}</span>` : ""}
      </div>
      <div class="row wrap" style="gap:10px;margin-top:16px">
        ${isVit ? "" : html`<button class="btn btn-gold" data-action="start-match" data-champion="${c.id}" ${c.is_benched ? "disabled" : ""}>${ic("play", "sm")}${t("profile.start")}</button>`}
        <button class="btn" data-action="edit-champion" data-id="${c.id}">${ic("edit", "sm")}${t("profile.edit")}</button>
        ${isVit ? "" : html`<button class="btn btn-ghost" data-action="add-quest" data-champion="${c.id}">${ic("plus", "sm")}${t("home.add_quest")}</button>`}
      </div>
      <div class="kv" style="margin-top:22px">
        <div><div class="stat-label">${isVit ? t("board.balance") : t("profile.weekly")}</div>
          <div class="stat-value num">${isVit ? `${Math.round(store.state.balance.cp_percent)}%` : c.mode === "normal" ? "—" : `${c.weekly.wins} / ${c.weekly.goal}`}</div>
          ${isVit ? html`<div class="stat-sub">${store.state.balance.is_balanced_week ? t("board.balanced") : t("board.balance_value", { cp: Math.round(store.state.balance.cp_percent) })}</div>` : c.mode === "normal" ? "" : html`<div style="margin-top:8px">${goalBar(c)}</div>`}</div>
        <div><div class="stat-label">${t("board.weekly_streak")}</div>
          <div class="row" style="gap:8px">${raw(flame(ws.current, 22))}<span class="stat-value num">${ws.current}</span></div>
          <div class="stat-sub">${t("profile.streak_best", { n: ws.best })}</div></div>
        ${isVit ? html`<div><div class="stat-label">${t("board.daily_streak")}</div><div class="stat-value num">${c.daily_streak ? c.daily_streak.current : 0}</div><div class="stat-sub">${t("vitality.today", { cp: store.state.balance.today_cp, cap: store.state.balance.daily_cp_cap })}</div></div>`
          : html`<div><div class="stat-label">${t("profile.mastery")}</div><div class="stat-value num">M${c.mastery_level}</div><div class="stat-sub">${c.mastery_next_hours ? t("profile.next_mastery", { h: Math.max(0, Math.round((c.mastery_next_hours - c.total_hours) * 10) / 10), n: c.mastery_level + 1 }) : ""}</div></div>`}
        <div><div class="stat-label">${isVit ? t("common.cp") : t("stats.focus_hours")}</div><div class="stat-value num">${isVit ? c.season_lp : c.total_hours}</div><div class="stat-sub">${isVit ? t("profile.season_cp", { cp: c.season_lp }) : c.today_wins ? t("champion_card.wins_left", { n: c.lp_wins_left_today }) : ""}</div></div>
      </div>
      ${p && !isVit ? lpSources(p) : ""}
    </div>
  </section>`;
}

function lpSources(p) {
  const entries = Object.entries(p.lp_by_source || {}).filter(([, v]) => v > 0);
  if (!entries.length) return "";
  const parts = entries.map(([k, v]) => ({ label: t(`sources.${k}`), value: v, color: SOURCE_COLORS[k] || "#7C8296" }));
  return html`<div style="margin-top:26px">${chartHead(t("profile.lp_sources"))}<div style="margin-top:12px">${split(parts)}</div></div>`;
}

// ── Skill tree ──────────────────────────────────────────────────────────
function treeSection(c) {
  const branches = c.branches || {};
  const names = Object.keys(branches);
  const maxBranches = store.rules.tree?.max_branches || 5;
  return html`
  <section class="section">
    <div class="section-head">
      <h2 class="section-title">${t("tree.title")} <span class="section-note">${c.nodes_done} / ${c.nodes_total}</span></h2>
      ${names.length < maxBranches ? html`<button class="btn sm" data-action="add-node" data-champion="${c.id}" data-branch="">${ic("branch", "sm")}${t("tree.add_branch")}</button>` : ""}
    </div>
    ${names.length ? html`<div class="tree">${names.map((b) => branchRow(c, b, branches[b]))}</div>`
      : html`<div class="empty">${t("tree.empty")} <button class="btn sm" style="margin-left:8px" data-action="add-node" data-champion="${c.id}">${ic("plus", "sm")}${t("tree.add_node")}</button></div>`}
  </section>`;
}

function branchRow(c, name, nodes) {
  const sorted = [...nodes].sort((a, b) => a.order_index - b.order_index);
  const parts = [];
  sorted.forEach((n, i) => {
    if (i > 0) parts.push(html`<span class="node-link${sorted[i - 1].state === "done" ? " lit" : ""}" aria-hidden="true"></span>`);
    parts.push(nodeChip(n));
  });
  return html`<div class="branch">
    <div class="branch-name">${name}</div>
    <div class="branch-nodes">${parts}<span class="node-link" aria-hidden="true" style="opacity:.5"></span>
      <button class="node add" data-action="add-node" data-champion="${c.id}" data-branch="${name}" aria-label="${t("tree.add_node")}: ${name}">${ic("plus", "sm")}</button></div>
  </div>`;
}

function nodeChip(n) {
  const open = store.ui.nodeMenu === n.id;
  const icoName = n.state === "done" ? "check" : n.state === "in_progress" ? "timer" : n.state === "locked" ? "lock" : "gem";
  const menu = [];
  if (n.state === "ready") menu.push(["in_progress", t("tree.start")], ["done", t("tree.finish")]);
  if (n.state === "in_progress") menu.push(["done", t("tree.finish")], ["ready", t("tree.reopen")]);
  if (n.state === "done") menu.push(["ready", t("tree.reopen")]);
  return html`<span class="node-wrap">
    <button class="node ${n.state}" data-action="node-menu" data-id="${n.id}" aria-expanded="${open}" data-tip="${esc(`${esc(n.title)} · ${esc(t(`tree.${n.state}`))}`)}">${ic(icoName, "sm")}<span>${n.title}</span></button>
    ${open && menu.length ? html`<div class="node-menu" role="menu">${menu.map(([st, label]) => html`<button role="menuitem" data-action="node-state" data-id="${n.id}" data-state="${st}">${label}</button>`)}</div>` : ""}
  </span>`;
}

function questSection(c, p) {
  const today = store.state.now.logical_day;
  const open = (store.state.open_tasks || []).filter((q) => q.champion_id === c.id);
  return html`
  <section class="section">
    <div class="section-head">
      <h2 class="section-title">${t("profile.quests")} <span class="section-note">${t("profile.open_quests")}: ${open.length} · ${t("profile.done_quests")}: ${p.quests_done}</span></h2>
      <button class="btn sm" data-action="add-quest" data-champion="${c.id}">${ic("plus", "sm")}${t("home.add_quest")}</button>
    </div>
    ${open.length ? html`<div class="ledger">${open.map((q) => questRow(q, { today, showChampion: false }))}</div>` : html`<p class="muted" style="font-size:14px">${t("home.no_quests")}</p>`}
  </section>`;
}

function deadlineSection(p) {
  return html`<section class="section">
    <div class="section-head"><h2 class="section-title">${t("nav.deadlines")}</h2><a class="btn btn-ghost sm" href="#/deadlines">${t("common.show_all")}</a></div>
    ${p.deadlines.filter((d) => !d.is_done).map((d) => html`<div class="dl-line">
      <div class="row" style="justify-content:space-between"><span style="font-weight:600">${d.title}</span>${paceStatus(d.pace)}</div>
      ${paceBar(d)}
      <div class="pace-legend"><span>${t("deadlines.progress", { done: d.matches_done, total: d.estimate_matches })}</span><span>${daysLeftText(d.pace.days_remaining)}</span></div>
    </div>`)}
  </section>`;
}

function outcomeChip(m) {
  if (!m.is_win) return html`<span class="chip">${t("outcomes.abandoned")}</span>`;
  const cls = { shipped: "gold", progress: "", stuck: "warn" }[m.outcome] || "";
  return html`<span class="chip ${cls}">${t(`outcomes.${m.outcome}`)}</span>`;
}

function historySection(p) {
  const rows = (p.matches || []).slice(0, store.ui.historyAll ? 200 : 8);
  return html`<section class="section">
    <div class="section-head"><h2 class="section-title">${t("profile.history")}</h2></div>
    ${rows.length ? html`<div class="ledger">${rows.map((m) => html`<div class="hist-row">
      <span class="when">${shortDate(m.date)} · ${m.start.slice(11, 16)}</span>
      <span>${m.task_title || m.note || html`<span class="faint">${m.duration_minutes} ${t("common.min")}</span>`}${m.task_title || m.note ? html` <span class="faint">· ${m.duration_minutes} ${t("common.min")}</span>` : ""}</span>
      <span class="out">${outcomeChip(m)}${m.guard ? html` <span class="faint" style="font-size:12px">${t(`guards.${m.guard}`)}</span>` : ""}</span>
      <span class="lp" style="color:${m.lp ? "var(--ivory)" : "var(--faint)"}">${m.lp ? `+${m.lp}` : "0"} LP</span>
    </div>`)}</div>
    ${(p.matches || []).length > 8 ? html`<button class="btn btn-ghost sm" style="margin-top:8px" data-action="toggle-history">${store.ui.historyAll ? t("common.hide") : t("common.show_all")}</button>` : ""}`
      : html`<p class="muted" style="font-size:14px">${t("profile.no_history")}</p>`}
  </section>`;
}

function blockerSection(p) {
  return html`<div>
    <h2 class="section-title" style="margin-bottom:12px">${t("profile.blockers")}</h2>
    ${p.blockers && p.blockers.length ? html`<div class="ledger">${p.blockers.slice(0, 6).map((b) => html`<div class="hist-row" style="grid-template-columns:72px 1fr">
      <span class="when">${shortDate(b.date)}</span><span>${b.note}</span></div>`)}</div>`
      : html`<p class="muted" style="font-size:14px">${t("profile.blockers_empty")}</p>`}
  </div>`;
}

function seasonSection(p) {
  return html`<div>
    <h2 class="section-title" style="margin-bottom:12px">${t("profile.seasons")}</h2>
    <div class="ledger">${(p.seasons || []).map((sn) => html`<div class="hist-row" style="grid-template-columns:auto 1fr auto">
      ${raw(crest(sn.tier, 26))}
      <span>${t("profile.season_label", { n: sn.season_key.split("-S")[1], year: sn.season_key.slice(0, 4) })}${sn.is_current ? html` <span class="chip gold" style="margin-left:6px">${t("profile.current_season")}</span>` : ""}</span>
      <span class="lp" style="text-align:right">${sn.rank}</span></div>`)}</div>
  </div>`;
}

function masterySection(c, p) {
  const path = p.mastery_path || [];
  return html`<section class="section">
    <div class="section-head"><h2 class="section-title">${t("profile.mastery_path")}</h2><span class="section-note">${t("profile.lifetime", { h: p.lifetime_hours })}</span></div>
    <div class="mastery">${path.map((m) => html`<div class="m-step${m.reached ? " on" : ""}" data-tip="${esc(`M${m.level}: ${m.hours} h`)}">
      <span class="m-gem" aria-hidden="true"></span><span class="m-level">M${m.level}</span><span class="m-hours">${m.hours} h</span></div>`)}</div>
  </section>`;
}

// ── Vitality profile ────────────────────────────────────────────────────
function vitalityBody(c, p) {
  const byWeek = new Map();
  (p.ledger || []).forEach((row) => {
    const d = new Date(row.local_day + "T12:00:00");
    const monday = addDays(row.local_day, -((d.getDay() + 6) % 7));
    byWeek.set(monday, (byWeek.get(monday) || 0) + row.points);
  });
  const weeks = [...byWeek.entries()].sort((a, b) => (a[0] < b[0] ? -1 : 1)).slice(-12);
  const recent = (p.ledger || []).slice(0, 12);
  return html`
  <section class="section two-col">
    <div>${chartHead(t("stats.cp"), t("board.balance_target", { target: store.state.balance.target_cp_percent, min: store.state.balance.balanced_min_percent }))}
      ${bars(weeks.map(([w, v], i) => ({ label: shortDate(w), value: v, highlight: i === weeks.length - 1, tip: `${esc(t("stats.week_of", { date: shortDate(w) }))}: <b>${v} CP</b>` })), { height: 180, unit: "CP", color: "#8FB89A" })}</div>
    <div>
      <h2 class="section-title" style="margin-bottom:12px">${t("vitality.log")}</h2>
      <div class="ledger">${recent.map((r) => html`<div class="hist-row" style="grid-template-columns:72px 1fr auto">
        <span class="when">${shortDate(r.local_day)}</span><span>${t(`care_actions.${r.note}`)}</span><span class="lp">${r.points ? `+${r.points}` : "0"} CP</span></div>`)}</div>
    </div>
  </section>`;
}
