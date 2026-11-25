// Season: the campaign hub (Revision 4, chunk V2) plus the ranked season (4l).
// Tabs: Season (overview, rules, unlocks, history), Story, Legends, World.
// Everything shown comes from /api/campaign, which already hides what is not yet open.
import { html, raw, t, store, get, shortDate, longDate } from "../core.js";
import { crest } from "../art.js";
import { ic } from "../components.js";
import { emblem, monogram, roman, seen } from "../campaign.js";

const KIND_ICON = { theme: "sun", timer_ring: "timer", event: "flag", victory: "trophy", border: "shield", finals: "flag", crest_gem: "gem", title: "star" };
const TABS = ["overview", "story", "legends", "world"];

export async function loadSeason() {
  const [unlocks, history, campaign, shop] = await Promise.all([
    get("/api/unlocks"), get("/api/season/history"), get("/api/campaign").catch(() => null), get("/api/shop").catch(() => null)]);
  store.ui.shopForWorld = shop;
  store.ui.unlocksData = unlocks;
  store.ui.seasonHistory = history;
  store.ui.campaign = campaign;
}

export function renderSeason(params = {}) {
  const tab = TABS.includes(params.id) ? params.id : "overview";
  const c = store.ui.campaign;
  const cur = c?.current;
  const sn = store.state.season;
  const sub = cur ? html`${cur.tagline}` : t(`season.themes.${sn.theme}`);
  const body = tab === "story" ? storyTab(c) : tab === "legends" ? legendsTab(c) : tab === "world" ? worldTab(c) : overviewTab(c);
  return html`
  <div class="page season-page">
    <header class="page-head"><div><h1 class="page-title">${cur ? cur.name : t("season.title")}</h1><p class="page-sub">${sub}</p></div></header>
    <nav class="camp-tabs" aria-label="${t("season.title")}">${TABS.map((k) => html`<a href="#/season${k === "overview" ? "" : `/${k}`}" aria-current="${k === tab ? "page" : "false"}">${t(`campaign.tabs.${k}`)}</a>`)}</nav>
    ${body}
  </div>`;
}

// ── Overview ────────────────────────────────────────────────────────────
function overviewTab(c) {
  const u = store.ui.unlocksData;
  const h = store.ui.seasonHistory;
  return html`
    ${c?.current ? campaignHero(c) : html`${c?.teaser ? teaserCard(c.teaser) : prologueCard()}${rankedHero()}`}
    ${c?.current ? rulesSection(c.current) : ""}
    ${u ? unlockSection(u) : html`<p class="muted" style="margin-top:24px">${t("common.loading")}…</p>`}
    ${u ? milestoneSection(u) : ""}
    ${h ? historySection(h) : ""}
    <p class="hint" style="margin-top:30px;max-width:70ch">${t("season.reset_note")}</p>`;
}

function campaignHero(c) {
  const cur = c.current;
  const sn = store.state.season;
  const act = cur.acts.find((a) => cur.week >= a.weeks[0] && cur.week <= a.weeks[1]) || cur.acts[cur.acts.length - 1];
  const total = sn.total_weeks;
  const daysLeft = Math.max(0, Math.round((Date.parse(`${cur.ends}T12:00:00`) - Date.parse(`${c.today}T12:00:00`)) / 864e5));
  const pct = Math.min(100, (cur.week / total) * 100);
  return html`<section class="camp-hero frame"><div class="frame-in">
    <div class="camp-emblem">${raw(emblem(cur.kind, { size: 150, tier: cur.saga }))}</div>
    <div class="camp-hero-text">
      <div class="camp-kicker">${c.saga ? t("campaign.tier", { n: roman(c.saga.tier), name: c.saga.name }) : ""}<span class="chip">${t(`campaign.kinds.${cur.kind}`)}</span></div>
      <p class="camp-region">${cur.region.name}. ${cur.region.feeling}</p>
      <div class="verse short">${(cur.invocation?.lines || []).slice(0, 4).map((l) => html`<span>${l || raw("&nbsp;")}</span>`)}</div>
      <div class="season-progress">
        <div class="meter" style="height:8px"><i style="width:${pct.toFixed(1)}%;background:var(--accent-2)"></i></div>
        <div class="pace-legend" style="margin-top:8px"><span>${t("campaign.week_act", { week: cur.week, total, act: roman(act.act), name: act.name })}</span><span>${t("season.days_left", { n: daysLeft })}</span></div>
      </div>
      <div class="row wrap" style="gap:10px;margin-top:18px">
        <a class="btn btn-gold" href="#/season/story">${ic("codex", "sm")}${t("campaign.read_story")}</a>
        <button class="btn" data-action="campaign-reveal">${ic("sparkle", "sm")}${t("campaign.replay")}</button>
        <button class="btn btn-ghost" data-action="play-recap" data-key="${store.state.pending_recap || sn.key}">${ic("play", "sm")}${t("season.play_recap")}</button>
      </div>
    </div>
  </div></section>
  ${cur.whisper ? html`<p class="whisper-line">${ic("pen", "sm")}<span><span class="faint">${t("campaign.whisper_label")}.</span> ${cur.whisper}</span></p>` : ""}`;
}

function prologueCard() {
  const first = store.ui.campaign?.locked?.[0];
  const days = store.rules?.campaign?.teaser_days ?? 14;
  const teaserDate = first ? shortDateFrom(first.starts, -days) : null;
  return html`<section class="camp-prologue frame quiet"><div class="frame-in">
    <div class="camp-emblem dim">${raw(emblem("rite", { size: 96 }))}</div>
    <div>
      <div class="camp-kicker">${t("campaign.prologue_kicker")}</div>
      <h2 class="camp-title">${t("campaign.prologue_title")}</h2>
      <p class="muted" style="margin-top:6px;max-width:60ch">${t("campaign.prologue_body", { days })}</p>
      ${teaserDate ? html`<p class="chip gold" style="margin-top:12px">${ic("lock", "sm")}${t("campaign.prologue_teaser", { date: teaserDate })}</p>` : ""}
    </div>
  </div></section>`;
}

export function teaserCard(tz, { compact = false } = {}) {
  const c = tz.theme?.colors || {};
  return html`<section class="camp-teaser${compact ? " compact" : ""}" style="--t-bg:${c.bg};--t-primary:${c.primary};--t-text:${c.text};--t-accent:${c.accent2}">
    <div class="camp-emblem">${raw(emblem(tz.kind, { size: compact ? 64 : 110, colors: c, draw: true }))}</div>
    <div class="grow">
      <div class="camp-kicker">${t("campaign.teaser_kicker")}</div>
      <h2 class="camp-title">${tz.name}</h2>
      <p class="teaser-hook">${tz.hook || tz.tagline}</p>
      <p class="teaser-when">${tz.days_left <= 1 ? t("campaign.teaser_day") : t("campaign.teaser_days", { n: tz.days_left })}</p>
    </div>
    ${compact ? html`<a class="btn sm" href="#/season">${t("campaign.teaser_link")}</a>` : ""}
  </section>`;
}

function rankedHero() {
  const s = store.state;
  const sn = s.season;
  const pct = Math.min(100, (sn.week_number / sn.total_weeks) * 100);
  const top = s.champions.filter((c) => !c.is_vitality && !c.is_benched).sort((a, b) => b.season_lp - a.season_lp)[0];
  return html`<section class="season-hero frame" style="margin-top:18px"><div class="frame-in">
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
  </div></section>`;
}

function rulesSection(cur) {
  const card = (label, name, about, lore) => html`<article class="lore-card frame quiet"><div class="frame-in">
    <div class="lc-label">${label}</div><h3 class="lc-name">${name}</h3><p class="lc-about">${about}</p>${lore ? html`<p class="lc-lore">${lore}</p>` : ""}
  </div></article>`;
  const r = cur.rewards;
  return html`<section class="section">
    <div class="section-head"><h2 class="section-title">${t("campaign.rules")}</h2></div>
    <div class="lore-grid">
      ${card(t("campaign.mechanic"), cur.mechanic.name, cur.mechanic.about, cur.mechanic.lore)}
      ${card(t("campaign.rule"), t(`campaign.kinds.${cur.kind}`), cur.rule.about, "")}
      ${card(t("campaign.event", { week: cur.event.week }), cur.event.name, cur.event.about, cur.event.lore)}
      ${card(t("campaign.finale"), cur.finale.name, cur.finale.about, cur.finale.lore)}
    </div>
    <div class="reward-row">
      <span class="lc-label">${t("campaign.rewards")}</span>
      <span class="reward"><b>${t("campaign.reward_title")}:</b> ${r.title}</span>
      <span class="reward"><b>${t("campaign.reward_crest")}:</b> ${r.crest}</span>
      <span class="reward"><b>${t("campaign.reward_border")}:</b> ${r.border}</span>
    </div>
  </section>`;
}

// ── Story ───────────────────────────────────────────────────────────────
function storyTab(c) {
  if (!c?.current && !c?.past?.length) return lockedTab(c);
  const cur = c.current;
  return html`
    ${cur ? html`<section class="section story-head">
      <div class="verse">${html`<span class="verse-title">${cur.invocation?.title || ""}</span>`}${(cur.invocation?.lines || []).map((l) => html`<span>${l || raw("&nbsp;")}</span>`)}</div>
      <p class="story-premise">${cur.premise}</p>
      <div class="acts">${cur.acts.map((a) => {
        const open = cur.week >= a.weeks[0];
        const now = open && cur.week <= a.weeks[1];
        return html`<div class="act${now ? " now" : ""}${open ? "" : " locked"}">
          <div class="act-n">${t("campaign.act", { n: roman(a.act) })}<span class="faint">${t("campaign.act_weeks", { a: a.weeks[0], b: a.weeks[1] })}</span></div>
          <div class="act-name">${a.name}</div>
          <p>${open ? a.summary : t("campaign.act_locked", { week: a.weeks[0] })}</p>
          ${open && a.twist ? html`<p class="act-twist">${ic("sparkle", "sm")}${a.twist}</p>` : ""}
        </div>`;
      })}</div>
    </section>
    <section class="section">
      <div class="section-head"><h2 class="section-title">${t("campaign.chapters")}</h2></div>
      ${chapterList(cur)}
    </section>
    ${cur.whispers?.length ? html`<section class="section">
      <div class="section-head"><h2 class="section-title">${t("campaign.whispers")}</h2></div>
      <ol class="whispers" reversed>${[...cur.whispers].reverse().map((w, i) => html`<li><span class="w-week">${t("campaign.rail_week", { week: cur.whispers.length - i })}</span>${w}</li>`)}</ol>
    </section>` : ""}` : ""}
    <section class="section">
      <div class="section-head"><h2 class="section-title">${t("campaign.past")}</h2></div>
      ${c.past?.length ? html`<div class="past-list">${[...c.past].reverse().map(pastSeason)}</div>` : html`<p class="muted">${t("campaign.past_none")}</p>`}
    </section>`;
}

function chapterList(s) {
  const all = [...s.chapters];
  const total = all.length + (s.chapters_locked || 0);
  const weeks = store.rules?.campaign?.chapter_weeks || [1, 3, 6, 9, 12, 15];
  const rows = [];
  for (let i = 0; i < total; i++) {
    const ch = all[i];
    if (ch) {
      const read = seen.isRead(s.key, ch.n);
      rows.push(html`<button class="chap-row${read ? " read" : " unread"}" data-action="open-chapter" data-key="${s.key}" data-n="${ch.n}">
        <span class="ch-n"><b>${roman(ch.n)}</b></span><span class="grow"><span class="ch-title">${ch.title}</span></span>
        ${read ? ic("check", "sm") : html`<span class="chip gold">${t("campaign.chapter_read")}</span>`}</button>`);
    } else {
      rows.push(html`<div class="chap-row locked"><span class="ch-n"><b>${roman(i + 1)}</b></span><span class="grow ch-locked">${ic("lock", "sm")}<span>${t("campaign.chapter_locked", { week: weeks[i] })}</span></span></div>`);
    }
  }
  return html`<div class="chapters">${rows}</div>`;
}

function pastSeason(p) {
  return html`<details class="past-season">
    <summary><span class="past-emblem">${raw(emblem(p.kind, { size: 44, colors: p.theme.colors }))}</span>
      <span class="grow"><span class="ps-name">${p.name}</span><span class="ps-meta">${p.key.replace("-S", " · Season ")} · ${t(`campaign.kinds.${p.kind}`)}</span></span>${ic("down", "sm")}</summary>
    <div class="ps-body">
      ${p.epilogue ? html`<div class="verse"><span class="verse-title">${p.epilogue.title}</span>${p.epilogue.lines.map((l) => html`<span>${l || raw("&nbsp;")}</span>`)}</div>` : ""}
      ${p.gift ? html`<p class="chip gold" style="margin:12px 0">${ic("gem", "sm")}${t("campaign.gift", { name: p.gift.name })}</p>` : ""}
      ${chapterList(p)}
    </div>
  </details>`;
}

function lockedTab(c) {
  return html`${c?.teaser ? teaserCard(c.teaser) : prologueCard()}<p class="muted" style="margin-top:18px">${t("campaign.locked_tab")}</p>`;
}

// ── Legends ─────────────────────────────────────────────────────────────
function legendsTab(c) {
  if (!c?.world?.legends?.length) return c?.current || c?.past?.length ? html`<p class="muted">${t("campaign.legends_empty")}</p>` : lockedTab(c);
  const cur = c.current;
  const regions = Object.fromEntries((c.world.regions || []).map((r) => [r.id, r.name]));
  const newId = cur?.legend?.id;
  const ordered = [...c.world.legends].sort((a, b) => (a.id === newId ? -1 : b.id === newId ? 1 : a.debut < b.debut ? 1 : -1));
  return html`<div class="legend-grid">${ordered.map((lg) => html`<button class="legend-card frame quiet" data-action="open-legend" data-id="${lg.id}"><div class="frame-in">
    ${raw(monogram(lg.name, 52))}
    <div class="lg-text"><span class="lg-name">${lg.name}</span>${lg.title ? html`<span class="lg-title">${lg.title}</span>` : ""}
      <span class="lg-region">${regions[lg.region] ? t("campaign.from_region", { region: regions[lg.region] }) : ""}</span></div>
    ${lg.id === newId ? html`<span class="chip gold lg-new">${t("campaign.new_legend")}</span>` : ""}
  </div></button>`)}</div>
  <p class="hint" style="margin-top:16px">${t("campaign.legends_more")}</p>`;
}

// ── World ───────────────────────────────────────────────────────────────
function worldTab(c) {
  const w = c?.world;
  if (!w?.lore || !Object.keys(w.lore).length) return lockedTab(c);
  const lore = w.lore;
  const reached = new Map((lore.stair || []).map((tr) => [tr.tier, tr]));
  return html`
    <section class="section world-intro">
      <h2 class="camp-title">${w.name}</h2>
      ${(w.premise || []).map((p) => html`<p>${p}</p>`)}
      ${w.rule_of_tone ? html`<p class="tone"><span class="lc-label">${t("campaign.tone")}</span>${w.rule_of_tone}</p>` : ""}
    </section>
    ${lore.creation ? html`<section class="section"><div class="verse center"><span class="verse-title">${lore.creation.title}</span>${lore.creation.lines.map((l) => html`<span>${l || raw("&nbsp;")}</span>`)}</div></section>` : ""}
    <section class="section">
      <div class="section-head"><h2 class="section-title">${t("campaign.tower")}</h2></div>
      <ol class="tier-ladder">${[10, 9, 8, 7, 6, 5, 4, 3, 2, 1].map((n) => {
        const tr = reached.get(n);
        return html`<li class="tier${tr ? " on" : ""}" style="--w:${100 - (n - 1) * 6}%">
          <span class="tier-n">${roman(n)}</span>
          ${tr ? html`<span class="tier-name">${tr.name}</span><span class="tier-ins">${tr.inscription.join(" ")}</span>` : html`<span class="tier-name faint">${t("campaign.tier_locked")}</span>`}
        </li>`;
      })}</ol>
    </section>
    <section class="section">
      <div class="section-head"><h2 class="section-title">${t("campaign.history")}</h2></div>
      <ol class="history">${(lore.history || []).map((hh) => html`<li><span class="h-era">${hh.era}</span><p>${hh.text}</p></li>`)}</ol>
      ${lore.bell ? html`<p class="lore-p">${lore.bell}</p>` : ""}
      ${lore.undertow ? html`<p class="lore-p">${lore.undertow}</p>` : ""}
    </section>
    ${(w.regions || []).length ? html`<section class="section">
      <div class="section-head"><h2 class="section-title">${t("campaign.regions")}</h2></div>
      <div class="lore-grid">${w.regions.map((r) => html`<article class="lore-card frame quiet"><div class="frame-in">
        <h3 class="lc-name">${r.name}</h3>${(r.lore || []).map((p) => html`<p class="lc-about">${p}</p>`)}<p class="lc-lore">“${r.saying}”</p>
        ${builtIn(r.id)}
      </div></article>`)}</div>
    </section>` : ""}
    ${(lore.factions || []).length ? html`<section class="section">
      <div class="section-head"><h2 class="section-title">${t("campaign.factions")}</h2></div>
      <dl class="factions">${lore.factions.map((f) => html`<dt>${f.name}</dt><dd>${f.text}</dd>`)}</dl>
    </section>` : ""}
    <section class="section two-col">
      <div><div class="section-head"><h2 class="section-title">${t("campaign.sayings")}</h2></div>
        <ul class="sayings">${(lore.sayings || []).map((x) => html`<li>${x}</li>`)}</ul></div>
      <div><div class="section-head"><h2 class="section-title">${t("campaign.words")}</h2></div>
        <dl class="factions">${Object.entries(w.terms || {}).map(([k, v]) => html`<dt>${k}</dt><dd>${v}</dd>`)}</dl></div>
    </section>`;
}

// World projects you finished in this region (Rewards, E2).
function builtIn(regionId) {
  const built = (store.ui.shopForWorld?.projects?.built || []).filter((b) => b.region_id === regionId);
  if (!built.length) return "";
  return html`<div class="region-built"><span class="lc-label">${t("campaign.you_built")}</span>
    <ul style="list-style:none;padding:0">${built.map((b) => html`<li>${ic("ember", "sm")}<span><b>${b.name}.</b> ${b.built}</span></li>`)}</ul></div>`;
}

function shortDateFrom(iso, days) {
  const d = new Date(`${iso}T12:00:00`);
  d.setDate(d.getDate() + days);
  return shortDate(d.toISOString().slice(0, 10));
}

// ── Ranked season sections (unchanged) ──────────────────────────────────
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
