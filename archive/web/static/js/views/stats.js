// Stats: compared only with your own past (section 4n).
import { html, raw, t, tObj, store, esc, get, shortDate } from "../core.js";
import { ic, champDot } from "../components.js";
import { bars, lines, heatmap, split, legend, table } from "../charts.js";

const PERIODS = ["week", "month", "season", "year", "all_time"];
const OUTCOME_COLORS = { shipped: "var(--gold-hi)", progress: "var(--gold)", stuck: "var(--placeholder)" };
const HOURS = Array.from({ length: 24 }, (_, h) => String(h).padStart(2, "0"));

export async function loadStats() {
  const period = store.ui.statsPeriod || "season";
  const cid = store.ui.statsChampion || "";
  const q = new URLSearchParams({ period });
  if (cid) q.set("champion_id", cid);
  store.ui.stats = await get(`/api/stats?${q}`);
  store.ui.statsKey = `${period}/${cid}`;
}

function tableToggle(id) {
  const on = store.ui.tables?.[id];
  return html`<button class="btn btn-ghost sm" data-action="toggle-table" data-id="${id}" aria-pressed="${!!on}">${ic("menu", "sm")}${on ? t("common.hide") : t("stats.table")}</button>`;
}
function head(id, title, sub = "") {
  return html`<div class="chart-head"><div><div class="chart-title">${title}</div>${sub ? html`<div class="chart-sub">${sub}</div>` : ""}</div>${id ? tableToggle(id) : ""}</div>`;
}
const showTable = (id) => !!store.ui.tables?.[id];

export function renderStats() {
  const s = store.state;
  const st = store.ui.stats;
  const period = store.ui.statsPeriod || "season";
  const champs = s.champions.filter((c) => !c.is_vitality);
  const periods = tObj("stats.periods");
  const filters = html`<div class="filters">
    <div class="seg" role="group" aria-label="${t("stats.title")}">${PERIODS.map((p) => html`<button data-action="set-period" data-period="${p}" aria-pressed="${p === period}">${periods[p] || p}</button>`)}</div>
    <select class="input" style="width:auto;min-width:200px" data-change="stats-champion" aria-label="${t("stats.all_champions")}">
      <option value="">${t("stats.all_champions")}</option>
      ${champs.map((c) => html`<option value="${c.id}" ${store.ui.statsChampion === c.id ? "selected" : ""}>${c.name}</option>`)}
    </select>
  </div>`;
  if (!st) return html`<div class="page"><header class="page-head"><div><h1 class="page-title">${t("stats.title")}</h1><p class="page-sub">${t("stats.subtitle")}</p></div></header>${filters}<p class="muted">${t("common.loading")}…</p></div>`;
  const empty = !st.total_matches;
  return html`
  <div class="page stats">
    <header class="page-head"><div><h1 class="page-title">${t("stats.title")}</h1><p class="page-sub">${t("stats.subtitle")}</p></div></header>
    ${filters}
    ${tiles(st)}
    ${empty ? html`<div class="empty"><div class="e-title">${t("stats.empty")}</div></div>` : html`
    <section class="chart-card">
      ${head("weekly", t("stats.weekly_bars"))}
      ${showTable("weekly") ? raw(table([t("stats.week_of", { date: "" }).trim(), t("stats.focus_hours")], st.weekly_bars.map((b) => [b.label, b.hours])))
        : bars(st.weekly_bars.map((b, i, arr) => ({ label: b.label, value: b.hours, highlight: i === arr.length - 1, tip: `${esc(t("stats.week_of", { date: b.label }))}: <b>${b.hours} h</b>` })), { height: 190, unit: "h", label: t("stats.weekly_bars") })}
    </section>
    <section class="chart-card">
      ${head("", t("stats.heatmap"), t("stats.heatmap_note"))}
      <div style="margin-top:12px">${raw(heatmap(st.calendar_heatmap, { label: t("stats.heatmap") }))}</div>
    </section>
    ${lpLines(st, s)}
    <section class="chart-card two-col">
      <div>${head("tod", t("stats.tod"), t("stats.tod_note"))}
        ${showTable("tod") ? raw(table([t("stats.tod"), t("common.min")], st.time_of_day.map((v, h) => [`${HOURS[h]}:00`, v]).filter((r) => r[1])))
          : bars(st.time_of_day.map((v, h) => ({ label: h % 3 === 0 ? HOURS[h] : "", value: v, tip: `${HOURS[h]}:00–${HOURS[(h + 1) % 24]}:00: <b>${v} ${esc(t("common.min"))}</b>` })), { height: 170, unit: t("common.min"), label: t("stats.tod") })}
      </div>
      <div>${head("wd", t("stats.weekday"), t("stats.weekday_note"))}
        ${showTable("wd") ? raw(table([t("stats.weekday"), t("common.min")], st.weekday_minutes.map((v, i) => [tObj("stats.weekdays")[i] || i, v])))
          : bars(st.weekday_minutes.map((v, i) => ({ label: (tObj("stats.weekdays")[i] || "").slice(0, 3), value: v, tip: `${esc(tObj("stats.weekdays")[i] || "")}: <b>${v} ${esc(t("common.min"))}</b>` })), { height: 170, unit: t("common.min"), label: t("stats.weekday") })}
      </div>
    </section>
    <section class="chart-card two-col">
      <div>${head("", t("stats.outcomes"))}
        <div style="margin-top:14px">${raw(split([
          { label: t("outcomes.shipped"), value: st.shipped_count, color: OUTCOME_COLORS.shipped },
          { label: t("outcomes.progress"), value: st.progress_count, color: OUTCOME_COLORS.progress },
          { label: t("outcomes.stuck"), value: st.stuck_count, color: OUTCOME_COLORS.stuck },
        ]))}</div>
        <div style="margin-top:26px">${head("", t("stats.blockers"))}
          ${st.top_blockers && st.top_blockers.length ? html`<ol class="blockers">${st.top_blockers.map((b) => html`<li>${b}</li>`)}</ol>` : html`<p class="muted" style="font-size:13.5px;margin-top:8px">${t("stats.no_blockers")}</p>`}</div>
      </div>
      <div>${head("bal", t("stats.balance_line"), t("board.balance_target", { target: store.state.balance.target_cp_percent, min: store.state.balance.balanced_min_percent }))}
        ${showTable("bal") ? raw(table([t("stats.week_of", { date: "" }).trim(), t("stats.balance")], st.balance_line.map((b) => [shortDate(b.week_start), `${b.cp_percent}%`])))
          : lines([{ name: t("stats.balance"), color: "#8FB89A", values: st.balance_line.map((b) => b.cp_percent) }], st.balance_line.map((b) => shortDate(b.week_start)),
            { height: 190, unit: "%", maxY: 100, directLabels: false, reference: { value: store.state.balance.balanced_min_percent, short: `${store.state.balance.balanced_min_percent}%`, label: t("stats.balanced_marker", { min: store.state.balance.balanced_min_percent }) }, label: t("stats.balance_line") })}
      </div>
    </section>
    ${styleCard(st)}`}
  </div>`;
}

function tiles(st) {
  return html`<div class="tiles">
    <div><div class="stat-label">${t("stats.focus_hours")}</div><div class="hero-num num">${st.total_focus_hours}</div>
      <div class="stat-sub">${t("stats.tile_matches", { n: st.wins_count })}</div></div>
    <div><div class="stat-label">${t("stats.ship_rate")}</div><div class="stat-value num">${Math.round(st.ship_rate)}%</div>
      <div class="stat-sub">${t("stats.tile_shipped", { n: st.shipped_count })}</div></div>
    <div><div class="stat-label">${t("stats.prime_rate")}</div><div class="stat-value num">${Math.round(st.prime_time_hit_rate)}%</div>
      <div class="stat-sub">${t("stats.tile_prime")}</div></div>
    <div><div class="stat-label">${t("stats.balance")}</div><div class="stat-value num">${Math.round(st.cp_percent)}%</div>
      <div class="stat-sub">${st.total_lp} LP · ${st.total_cp} CP</div></div>
  </div>`;
}

function lpLines(st, s) {
  const series = (st.lp_lines || []).filter((l) => l.points.some((p) => p.lp > 0));
  if (!series.length) return "";
  const pts = series[0].points;
  const labels = pts.map((p) => shortDate(p.date));
  const data = series.map((l) => ({ name: l.name, color: l.color, values: l.points.map((p) => p.lp) }));
  return html`<section class="chart-card">
    ${head("lp", t("stats.lp_lines"), t("stats.lp_lines_note"))}
    ${showTable("lp") ? raw(table([t("champions.title"), "LP"], series.map((l) => [l.name, l.points[l.points.length - 1].lp])))
      : html`${lines(data, labels, { height: 230, unit: "LP", label: t("stats.lp_lines") })}${raw(legend(data))}`}
  </section>`;
}

function styleCard(st) {
  const label = st.play_style;
  const detail = st.play_style_detail || {};
  return html`<section class="chart-card">
    <div class="style-card frame quiet"><div class="frame-in row" style="gap:20px;align-items:flex-start">
      <span class="style-gem" aria-hidden="true">${ic("sparkle", "lg")}</span>
      <div class="grow">
        <div class="stat-label">${t("stats.play_style")}</div>
        <div class="style-name">${label}</div>
        <p class="muted" style="margin-top:4px;font-size:14px">${t(`play_styles.${label}`)}</p>
      </div>
      <div class="style-facts">
        ${detail.weeks ? html`<div><b class="num">${detail.weeks_met}/${detail.weeks}</b> ${t("stats.fact_goal_weeks")}</div><div><b class="num">${detail.balanced_weeks}/${detail.weeks}</b> ${t("stats.fact_balanced_weeks")}</div>` : ""}
        ${detail.early_share !== undefined ? html`<div><b class="num">${Math.round(detail.early_share * 100)}%</b> ${t("stats.fact_early")}</div>` : ""}
      </div>
    </div></div>
  </section>`;
}
