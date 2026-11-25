// Settings: work and sleep, today view, sound and motion, links, iPhone, data.
import { html, t, store, esc, get, shortDate } from "../core.js";
import { ic, champDot } from "../components.js";

export async function loadSettings() {
  const [backups, sync, recipes, storage] = await Promise.all([
    get("/api/backups").catch(() => ({ backups: [] })),
    get("/api/sync/status").catch(() => null),
    get("/api/shortcuts/recipes").catch(() => ({ shortcuts: [] })),
    get("/api/storage").catch(() => null),
  ]);
  store.ui.storage = storage;
  store.ui.backups = backups.backups || [];
  store.ui.sync = sync;
  store.ui.recipes = recipes.shortcuts || [];
}

const toggle = (key, on, label) => html`<button class="toggle" role="switch" aria-checked="${!!on}" data-action="toggle-setting" data-key="${key}" aria-label="${label}"></button>`;
const row = (label, hint, ctl, id = "") => html`<div class="set-row"${id ? html` id="${id}"` : ""}><div><span class="label">${label}</span>${hint ? html`<span class="hint">${hint}</span>` : ""}</div><div class="ctl">${ctl}</div></div>`;
const minutesInput = (name, value, label) => html`<input class="input" style="width:90px" type="number" min="0" max="240" step="5" name="${name}" value="${value}" data-change="setting" aria-label="${label}"><span class="faint">${t("settings.minutes")}</span>`;
const timeInput = (name, value, label) => html`<input class="input time" type="time" name="${name}" value="${value || ""}" data-change="setting" aria-label="${label}">`;

export function renderSettings() {
  const s = store.state;
  const st = s.settings;
  const champs = s.champions.filter((c) => !c.is_vitality);
  const origin = location.origin;
  return html`
  <div class="page settings">
    <header class="page-head"><div><h1 class="page-title">${t("settings.title")}</h1><p class="page-sub">${t("settings.subtitle")}</p></div></header>

    <section class="set-group" id="work"><h2>${t("settings.work")}</h2>
      ${row(t("settings.shift_times"), t("settings.shift_times_hint"), html`
        <div class="time-grid">${["am", "pm", "full"].map((ty) => html`
          <span class="faint">${t(`schedule.types_long.${ty}`)}</span>${timeInput(`day_${ty}_start`, st[`day_${ty}_start`], `${t(`schedule.types_long.${ty}`)} ${t("settings.from")}`)}<span class="faint">${t("settings.to")}</span>${timeInput(`day_${ty}_end`, st[`day_${ty}_end`], `${t(`schedule.types_long.${ty}`)} ${t("settings.to")}`)}`)}
        </div>`)}
      ${row(t("settings.regular_bedtime"), t("settings.regular_bedtime_hint", { h: store.rules.limits.bedtime_cutoff_hours }), timeInput("regular_bedtime", st.regular_bedtime, t("settings.regular_bedtime")))}
      ${row(t("settings.get_ready"), t("settings.get_ready_hint"), minutesInput("get_ready_minutes", st.get_ready_minutes, t("settings.get_ready")))}
      ${row(t("settings.wind_down"), t("settings.wind_down_hint"), minutesInput("wind_down_minutes", st.wind_down_minutes, t("settings.wind_down")))}
      ${row(t("settings.travel"), t("settings.travel_hint"), minutesInput("travel_minutes", st.travel_minutes, t("settings.travel")))}
      ${row(t("settings.prime"), t("settings.prime_hint"), html`
        <div class="time-grid">${["am", "pm", "full", "off"].map((ty) => html`
          <span class="faint">${t(`settings.prime_${ty}`)}</span>${timeInput(`prime_${ty}_start`, st[`prime_${ty}_start`], `${t(`settings.prime_${ty}`)} ${t("settings.from")}`)}<span class="faint">${t("settings.to")}</span>${timeInput(`prime_${ty}_end`, st[`prime_${ty}_end`], `${t(`settings.prime_${ty}`)} ${t("settings.to")}`)}`)}
        </div>`)}
      ${row(t("settings.capacity"), t("settings.capacity_hint"), html`<input class="input" style="width:100px" type="number" min="1" max="80" name="capacity" value="${st.capacity}" data-change="setting" aria-label="${t("settings.capacity")}"><span class="faint">${t("common.matches")}</span>`)}
      <div class="set-row"><div></div><div class="ctl"><a class="btn sm" href="#/schedule">${ic("calendar", "sm")}${t("settings.edit_schedule")}</a></div></div>
    </section>

    <section class="set-group"><h2>${t("settings.focus")}</h2>
      ${row(t("settings.low_decision"), t("settings.low_decision_hint"), toggle("low_decision_mode", s.low_decision_mode, t("settings.low_decision")))}
    </section>

    <section class="set-group"><h2>${t("settings.experience")}</h2>
      ${row(t("settings.sound"), t("settings.sound_hint"), toggle("sound", st.sound, t("settings.sound")))}
      ${row(t("settings.reduce_motion"), t("settings.reduce_motion_hint"), toggle("reduce_motion", s.reduce_motion, t("settings.reduce_motion")))}
      ${row(t("settings.macos_focus"), t("settings.macos_focus_hint"), toggle("focus_mode", st.focus_mode, t("settings.macos_focus")))}
      ${row(t("settings.notifications"), t("settings.notifications_hint"), html`<span class="chip">${t("common.no")}</span>`)}
    </section>

    <section class="set-group"><h2>${t("settings.links")}</h2>
      ${row(t("settings.obsidian"), t("settings.obsidian_hint"), html`<input class="input" name="obsidian_vault" value="${st.obsidian_vault || ""}" placeholder="~/Obsidian/Vault" data-change="setting" aria-label="${t("settings.obsidian")}">`)}
      ${store.ui.storage?.configured ? "" : row(t("settings.icloud"), t("settings.icloud_hint"), html`<input class="input" name="icloud_folder" value="${st.icloud_folder || ""}" placeholder="iCloud Drive/HabitArena" data-change="setting" aria-label="${t("settings.icloud")}">`)}
      <div class="set-row"><div><span class="label">${t("settings.trello")}</span><span class="hint">${t("settings.trello_hint")}</span></div>
        <form class="ctl stack" data-submit="trello" autocomplete="off">
          <input class="input" name="trello_api_key" placeholder="${st.trello_configured ? t("settings.trello_saved") : t("settings.trello_key")}" aria-label="${t("settings.trello_key")}">
          <input class="input" name="trello_token" type="password" placeholder="${st.trello_configured ? t("settings.trello_saved") : t("settings.trello_token")}" aria-label="${t("settings.trello_token")}">
          <input class="input" name="trello_list_id" placeholder="${t("settings.trello_list")}" aria-label="${t("settings.trello_list")}">
          <select class="input" name="trello_champion_id" aria-label="${t("settings.trello_champion")}">${champs.map((c) => html`<option value="${c.id}">${c.name}</option>`)}</select>
          <div class="row" style="gap:8px;justify-content:flex-end;width:100%"><button class="btn sm" type="submit">${t("common.save")}</button><button class="btn sm" type="button" data-action="trello-import" ${st.trello_configured ? "" : "disabled"}>${ic("down", "sm")}${t("settings.trello_import")}</button></div>
        </form></div>
    </section>

    ${iphoneSection(s, champs, origin)}

    ${dataSection(s)}

    <section class="set-group"><h2>${t("keys.title")}</h2>
      <div class="keys">${[["Space", t("keys.space")], ["N", t("keys.n")], ["⌘K", t("keys.k")], ["⌘Z", t("keys.undo")], ["⇧⌘Z", t("keys.redo")], ["?", t("keys.q")], ["1–5", t("keys.digits")], ["Esc", t("keys.esc")], ["← →", t("keys.arrows")], ["G then T/C/D/S", t("keys.g")]].map(([k, d]) => html`<div><kbd>${k}</kbd><span>${d}</span></div>`)}</div>
    </section>

    <p class="hint" style="margin-top:34px">${t("settings.version")} · ${t("settings.timezone", { h: "04" })}</p>
  </div>`;
}

function iphoneSection(s, champs, origin) {
  const sync = store.ui.sync;
  const recipes = store.ui.recipes || [];
  return html`<section class="set-group"><h2>${t("settings.iphone")}</h2>
    <p class="hint" style="max-width:70ch;margin-bottom:6px">${t("settings.iphone_hint")}</p>
    ${row(t("settings.sync_now"), sync ? `${t("settings.last_sync", { time: sync.last_sync ? sync.last_sync.replace("T", " ").slice(0, 16) : t("settings.never") })} · ${t("settings.devices")}: ${(sync.known_devices || []).join(", ") || "mac"}` : "",
      html`<button class="btn sm" data-action="sync-now">${ic("sync", "sm")}${t("settings.sync_now")}</button>`)}
    ${row(t("settings.summary"), sync && sync.has_summary_file ? sync.icloud_path : "", html`<a class="btn btn-ghost sm" href="/api/sync/summary" target="_blank" rel="noopener">${ic("note", "sm")}summary.json</a>`)}
    <div class="set-row" style="grid-template-columns:minmax(0, 1fr)"><div><span class="label">${t("settings.shortcuts")}</span></div>
      <div>${recipes.map((r) => html`<details class="recipe">
        <summary><span class="label" style="display:inline">${r.name}</span> <span class="hint">· ${r.voice_trigger || ""}</span></summary>
        <p class="hint" style="margin-top:6px">${r.description}</p>
        <ol>${(r.steps || []).map((st) => html`<li>${typeof st === "string" ? st : st.text || st.action || JSON.stringify(st)}</li>`)}</ol>
        <div class="label" style="margin:10px 0 6px">${t("settings.event_line")}</div>
        <div class="code" id="recipe-${r.id}">${r.event_line}</div>
        <button class="btn btn-ghost sm" style="margin-top:6px" data-action="copy" data-target="#recipe-${r.id}">${t("settings.copy")}</button>
      </details>`)}</div></div>
    <div class="set-row" style="grid-template-columns:minmax(0, 1fr)"><div><span class="label">${t("settings.nfc")}</span><span class="hint">${t("settings.nfc_hint")}</span></div>
      <div class="ledger" style="border-top:0">${champs.filter((c) => !c.is_benched).map((c) => {
        const url = `${origin}/start?champion=${encodeURIComponent(c.id)}`;
        return html`<div class="ledger-row" style="min-height:42px"><span class="row" style="gap:8px;min-width:160px">${champDot(c)}${c.name}</span><code class="grow faint" style="font-size:12.5px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">${url}</code><button class="btn btn-ghost sm" data-action="copy" data-copy="${url}">${t("settings.copy")}</button></div>`;
      })}</div></div>
  </section>`;
}

// Data (Revision 6, D2 and D3): where each kind of file lives, and how each safety copy is doing.
const when = (iso) => (iso ? `${shortDate(iso.slice(0, 10))} ${iso.slice(11, 16)}` : "");
const prettyPath = (p) => p.replace(/^\/Users\/[^/]+\/Library\/Mobile Documents\/com~apple~CloudDocs/, "iCloud Drive").replace(/^\/Users\/[^/]+/, "~");
const kb = (bytes) => (bytes / 1024).toFixed(1);
const pathLine = (path) => html`<code class="path-line" title="${path}">${prettyPath(path)}</code>`;
const showBtn = (kind) => html`<button class="btn btn-ghost sm" data-action="reveal-folder" data-kind="${kind}">${ic("folder", "sm")}${t("settings.show")}</button>`;
function dataSection(s) {
  const d = store.ui.storage;
  const tm = s.backup_reminder || {};
  const tmRules = store.rules?.backup?.time_machine || {};
  const backups = store.ui.backups || [];
  if (!d) return "";
  const h = d.history || {};
  const histLine = !h.configured ? t("settings.history_none")
    : h.last_error ? t("settings.history_error", { time: when(h.last_run), error: h.last_error })
    : h.last_pushed && h.last_pushed === h.last_ok ? t("settings.history_ok", { time: when(h.last_ok) })
    : h.last_ok ? t("settings.history_local", { time: when(h.last_ok) }) : t("settings.history_none");
  const drill = d.drill;
  const tmLine = tm.last_backup ? t(tm.source === "you" ? "settings.tm_last_you" : "settings.tm_last", { date: shortDate(tm.last_backup) })
    : tm.mac_checked ? t("settings.tm_none") : t("settings.tm_unknown");
  return html`
    <section class="set-group" id="data"><h2>${t("settings.where_title")}</h2>
      <p class="hint" style="max-width:70ch;margin-bottom:6px">${d.configured ? t("settings.data_hint") : t("settings.where_moved_no")}</p>
      ${row(t("settings.where_events"), html`${t("settings.where_events_hint")} <span class="faint">· ${t("settings.where_events_meta", { n: d.events.count.toLocaleString("en-US"), kb: kb(d.events.bytes) })}</span>${pathLine(d.events.path)}`, showBtn("events"))}
      ${row(t("settings.where_db"), html`${t("settings.where_db_hint")}${pathLine(d.data.path)}`, showBtn("data"))}
      ${row(t("settings.where_cloud"), html`${t("settings.where_cloud_hint")}${d.cloud.last_sync ? html` <span class="faint">· ${t("settings.last_sync", { time: when(d.cloud.last_sync) })}</span>` : ""}${pathLine(d.cloud.path)}`, showBtn("cloud"))}
    </section>

    <section class="set-group"><h2>${t("settings.safety_title")}</h2>
      ${row(t("settings.history"), html`${t("settings.history_hint")}<span class="status-line${h.last_error ? " warn" : h.configured ? " ok" : ""}">${histLine}</span>${h.configured ? pathLine(h.path) : ""}`,
        h.configured ? html`<button class="btn sm" data-action="history-now">${ic("sync", "sm")}${t("settings.history_now")}</button>` : "")}
      ${row(t("settings.backups"), html`${t("settings.backups_hint2", { minutes: d.backups.every_minutes, hours: d.backups.keep_all_hours, days: d.backups.keep_daily_days, weeks: d.backups.keep_weekly_weeks })}${d.backups.newest ? html`<span class="status-line ok">${t("settings.backups_meta", { n: d.backups.count, date: when(d.backups.newest) })}</span>` : ""}${pathLine(d.backups.path)}`,
        html`<button class="btn sm" data-action="backup-now">${ic("archive", "sm")}${t("settings.backup_now")}</button>`)}
      ${backups.length ? html`<details class="recipe backup-list"><summary><span class="hint">${t("settings.restore_list", { n: backups.length })}</span></summary><div class="ledger" style="border-top:0">${backups.map((b) => html`<div class="ledger-row" style="min-height:44px">
        <div class="grow"><div class="l-title" style="font-size:13.5px">${b.modified.replace("T", " ")}</div><div class="l-meta">${b.file_name} · ${b.size_kb} KB</div></div>
        <button class="btn btn-ghost sm" data-action="restore-backup" data-name="${b.file_name}">${ic("undo", "sm")}${t("settings.restore")}</button></div>`)}</div></details>` : ""}
      ${row(t("settings.drill"), html`${t("settings.drill_hint")}<span class="status-line${drill ? (drill.ok ? " ok" : " warn") : ""}">${drill ? t(drill.ok ? "settings.drill_ok" : "settings.drill_fail", { date: when(drill.at) }) : t("settings.drill_never")}</span>`, "")}
      ${row(t("settings.tm"), html`${t("settings.tm_hint", { days: tm.remind_after_days ?? tmRules.remind_after_days, n: tmRules.reward_embers, every: tmRules.reward_every_days })}<span class="status-line">${tmLine}</span>`,
        html`<button class="btn btn-ghost sm" data-action="open-time-machine">${t("backup.open_tm")}</button>${toggle("tm_reminder", tm.enabled, t("settings.tm"))}`)}
    </section>`;
}
