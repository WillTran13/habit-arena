// Habit Arena on the phone, with Scriptable: the shared core (events, the outbox, iCloud).
// The app is "Habit Arena.js". These files come from the repo (phone/scriptable), copied into
// Scriptable's iCloud folder by `./build.sh phone`; edit them there, not on the phone.
//
// The phone writes only its own file, events/iphone.jsonl in the HabitArena folder (SPEC 4n),
// in the same event format as the iPhone app (ArenaCore Commands.swift). The Mac pulls that file,
// joins it by event id and counts everything. The phone never computes LP: summary.json, which
// the Mac writes, has the numbers.
//
// Safety: every event goes into a local outbox first (on this phone, not in iCloud). A flush
// downloads iphone.jsonl, keeps every line it has, adds the outbox lines it does not have yet
// (by event id), and writes it back. A file that cannot be read is never overwritten: the lines
// wait in the outbox for the next try.

const BOOKMARK = "HabitArena"            // Scriptable > Settings > File Bookmarks: iCloud Drive/HabitArena
const DEVICE = "iphone"
const STATE_FILE = "habit-arena-phone.json"
const CONFIG_FILE = "HA Config.json"     // made by ./build.sh phone from config/rules.json and locales/en.json
const KEEP_IDS = 400                     // event ids remembered as sent

const local = FileManager.local()
const cloud = FileManager.iCloud()

// ── Config: numbers from config/rules.json, words from locales/en.json ─────────────

function loadConfig() {
  const p = cloud.joinPath(cloud.documentsDirectory(), CONFIG_FILE)
  if (!cloud.fileExists(p)) throw new Error("HA Config.json is missing. On the Mac: ./build.sh phone")
  return JSON.parse(cloud.readString(p))
}

let CONFIG = null
function config() { return CONFIG || (CONFIG = loadConfig()) }

/** A text from locales/en.json "phone", with {name} filled in. A count of one uses the "_one" key. */
function t(key, vars) {
  const words = config().words
  vars = vars || {}
  let s = (vars.n === 1 && words[key + "_one"] != null) ? words[key + "_one"] : words[key]
  if (s == null) return key
  return String(s).replace(/\{(\w+)\}/g, (m, k) => (vars[k] != null ? String(vars[k]) : m))
}

// ── Time and ids (the same shapes as the engine) ────────────────────────────

/** UTC, seconds, "+00:00": "2026-11-25T18:04:05+00:00" (as Python's isoformat). */
function iso(date) {
  return date.toISOString().replace(/\.\d{3}Z$/, "+00:00")
}

function parseTime(s) {
  if (!s) return null
  const d = new Date(s)
  return isNaN(d.getTime()) ? null : d
}

/** "m_1a2b3c4d5e": a short id like the engine's newID(prefix). */
function newID(prefix) { return prefix + "_" + UUID.string().replace(/-/g, "").toLowerCase().slice(0, 10) }

function makeEvent(type, data, at) {
  return {
    event_id: UUID.string().toLowerCase(),
    device: DEVICE,
    event_type: type,
    timestamp: iso(at || new Date()),
    data: data,
  }
}

// ── Local state: the running match, the outbox, ids already sent ───────────────

function statePath() { return local.joinPath(local.documentsDirectory(), STATE_FILE) }

function loadState() {
  const p = statePath()
  let s = {}
  if (local.fileExists(p)) {
    try { s = JSON.parse(local.readString(p)) } catch (e) { s = {} }
  }
  s.active = s.active || null          // the match this phone runs
  s.outbox = s.outbox || []            // events not yet in iphone.jsonl
  s.sent = s.sent || []                // event ids already in iphone.jsonl
  s.ignored = s.ignored || []          // Mac match ids the user cleared ("it ended on the Mac")
  s.handled = s.handled || []          // Mac match ids this phone finished or canceled
  s.recent = s.recent || []            // the last actions, for Undo
  return s
}

function saveState(s) {
  s.sent = s.sent.slice(-KEEP_IDS)
  s.ignored = s.ignored.slice(-50)
  s.handled = s.handled.slice(-50)
  local.writeString(statePath(), JSON.stringify(s))
}

/**
 * Queue events, save, then try to write them to iCloud. Returns the flush result. With a label,
 * the events can be undone from the menu (each phone event is its own action in the engine).
 */
async function record(state, events, label) {
  for (const e of events) state.outbox.push(e)
  if (label && events.length) {
    state.recent = (state.recent || []).concat([{ ids: events.map(e => e.event_id), label: label, at: iso(new Date()) }]).slice(-10)
  }
  saveState(state)
  return await flush(state)
}

// ── iCloud: the HabitArena folder ───────────────────────────────────────────

function folder() {
  if (!cloud.bookmarkExists(BOOKMARK)) return null
  return cloud.bookmarkedPath(BOOKMARK)
}

/**
 * "present" (on the phone, readable), "absent" (no such file anywhere) or "cloud-only" (iCloud
 * has it but could not bring it down now). iOS may list a file it has not downloaded only as a
 * placeholder, ".name.icloud": that file exists, and writing a new one would replace it.
 */
async function fileState(path) {
  const cut = path.lastIndexOf("/")
  const dir = path.slice(0, cut), name = path.slice(cut + 1)
  const placeholder = "." + name + ".icloud"
  let listed = cloud.fileExists(path) || cloud.fileExists(cloud.joinPath(dir, placeholder))
  if (!listed) {
    try { const names = cloud.listContents(dir); listed = names.includes(name) || names.includes(placeholder) } catch (e) { return "cloud-only" }
  }
  if (!listed) return "absent"
  try { await cloud.downloadFileFromiCloud(path) } catch (e) { return "cloud-only" }
  if (!cloud.fileExists(path)) return "cloud-only"
  if (cloud.isFileStoredIniCloud(path) && !cloud.isFileDownloaded(path)) return "cloud-only"
  return "present"
}

async function ensureDownloaded(path) { return (await fileState(path)) === "present" }

/** The event ids in a jsonl text; a broken line is kept as it is and has no id. */
function idsIn(text) {
  const ids = new Set()
  for (const line of text.split("\n")) {
    if (!line.trim()) continue
    try {
      const e = JSON.parse(line)
      if (e && typeof e.event_id === "string") ids.add(e.event_id)
    } catch (err) { /* a cut-off line: kept in the file, never counted */ }
  }
  return ids
}

/** The new text of iphone.jsonl: every old line kept, the missing events added on fresh lines. */
function joined(oldText, events) {
  const have = idsIn(oldText)
  const add = events.filter(e => !have.has(e.event_id)).map(e => JSON.stringify(e))
  if (add.length === 0) return { text: oldText, added: 0 }
  let text = oldText
  if (text.length > 0 && !text.endsWith("\n")) text += "\n"   // never join a cut-off line
  return { text: text + add.join("\n") + "\n", added: add.length }
}

/**
 * Write the outbox into events/iphone.jsonl. Returns {ok, written, waiting, problem}.
 * Never overwrites a file it could not read; a failed flush keeps the outbox.
 */
async function flush(state) {
  if (state.outbox.length === 0) return { ok: true, written: 0, waiting: 0 }
  const root = folder()
  if (!root) return { ok: false, written: 0, waiting: state.outbox.length, problem: t("no_bookmark") }
  const dir = cloud.joinPath(root, "events")
  if (!cloud.fileExists(dir)) return { ok: false, written: 0, waiting: state.outbox.length, problem: t("not_folder") }
  const path = cloud.joinPath(dir, DEVICE + ".jsonl")
  try {
    let old = ""
    const there = await fileState(path)
    if (there === "cloud-only") throw new Error(t("read_failed"))
    if (there === "present") {
      old = cloud.readString(path)
      if (old == null) throw new Error(t("read_failed"))
    }
    const out = joined(old, state.outbox)
    if (out.added > 0) {
      cloud.writeString(path, out.text)
      // Check it landed before the outbox lets go.
      const back = cloud.readString(path) || ""
      const ids = idsIn(back)
      const missing = state.outbox.filter(e => !ids.has(e.event_id))
      if (missing.length > 0) throw new Error(t("write_failed"))
    }
    // Save against the file as it is now: a widget and the app can run at the same time, and
    // this run must not undo what the other saved (a match it started, say).
    const done = new Set(state.outbox.map(e => e.event_id))
    const fresh = loadState()
    fresh.outbox = fresh.outbox.filter(e => !done.has(e.event_id))
    for (const id of done) fresh.sent.push(id)
    saveState(fresh)
    state.outbox = fresh.outbox
    state.sent = fresh.sent
    return { ok: true, written: out.added, waiting: state.outbox.length }
  } catch (err) {
    saveState(state)
    return { ok: false, written: 0, waiting: state.outbox.length, problem: String(err.message || err) }
  }
}

/**
 * Whether the Mac (or another device) already finished or canceled this phone's match: then the
 * phone lets it go. Reads the other devices' event files for lines with the match's id.
 */
async function endedElsewhere(active) {
  const root = folder()
  if (!root || !active) return false
  const dir = cloud.joinPath(root, "events")
  let names = []
  try { names = cloud.listContents(dir) } catch (e) { return false }
  for (const n of names) {
    const name = n.replace(/^\.(.+)\.icloud$/, "$1")
    if (!name.endsWith(".jsonl") || name === DEVICE + ".jsonl") continue
    const p = cloud.joinPath(dir, name)
    if ((await fileState(p)) !== "present") continue
    let text = ""
    try { text = cloud.readString(p) || "" } catch (e) { continue }
    if (!text.includes(active.id)) continue
    for (const line of text.split("\n")) {
      if (!line.includes(active.id)) continue
      try {
        const e = JSON.parse(line)
        if ((e.event_type === "match_finished" || e.event_type === "match_canceled") && e.data &&
            (e.data.id === active.id || e.data.start_id === active.id)) return true
      } catch (err) { /* a cut-off line */ }
    }
  }
  return false
}

/** summary.json from the Mac (downloaded first), or null. */
async function summary() {
  const root = folder()
  if (!root) return null
  const p = cloud.joinPath(root, "summary.json")
  try {
    if (!(await ensureDownloaded(p))) return null
    return JSON.parse(cloud.readString(p))
  } catch (err) { return null }
}

// ── Matches ─────────────────────────────────────────────────────────────────

function rules() { return config().rules }

/** Minutes for a length choice: "normal", "long" (energy high) or "warmup" (the engine's matchMinutes). */
function plannedMinutes(champion, choice) {
  const m = rules().match
  if (choice === "warmup") return m.warmup_minutes
  const base = (champion && champion.default_duration) || m.default_duration_minutes
  if (choice === "long") {
    const f = (m.energy_length && m.energy_length.high) || 2
    return Math.min(m.long_match_max_minutes, Math.round(base * f / 5) * 5)
  }
  return base
}

/** Seconds of match time so far: the clock, less the pauses. */
function elapsedSeconds(active, now) {
  now = now || new Date()
  const start = parseTime(active.start_time)
  if (!start) return 0
  let paused = active.paused_seconds || 0
  if (active.paused_at) paused += Math.max(0, (now - parseTime(active.paused_at)) / 1000)
  return Math.max(0, Math.floor((now - start) / 1000 - paused))
}

/** When the planned time is over (the clock moved by the pauses), or null while paused. */
function endDate(active) {
  if (active.paused_at) return null
  const start = parseTime(active.start_time)
  return new Date(start.getTime() + ((active.paused_seconds || 0) + active.planned_minutes * 60) * 1000)
}

/** The running match: this phone's own, or one the Mac started (from summary.json). */
function currentMatch(state, sum) {
  if (state.active) return state.active
  const m = sum && sum.active_match
  if (m && m.id && !state.ignored.includes(m.id) && !state.handled.includes(m.id)) {
    return { id: m.id, champion_id: m.champion_id, champion_name: m.champion_name, start_time: m.start_time,
             planned_minutes: m.planned_minutes, task_id: m.task_id || null, paused_seconds: 0, from_mac: true }
  }
  return null
}

function startEvents(state, champion, choice, task) {
  const now = new Date()
  const planned = Math.max(1, Math.min(180, plannedMinutes(champion, choice)))
  const id = newID("m")
  const data = {
    id: id, champion_id: champion.id, task_id: task ? task.id : null, deadline_id: null,
    start_time: iso(now), planned_duration_minutes: planned, is_warmup: choice === "warmup",
    energy: choice === "long" ? "high" : "medium",
  }
  state.active = {
    id: id, champion_id: champion.id, champion_name: champion.name, start_time: data.start_time,
    planned_minutes: planned, task_id: data.task_id, task_title: task ? task.title : null,
    is_warmup: data.is_warmup, paused_seconds: 0, paused_at: null,
  }
  return [makeEvent("match_started", data, now)]
}

function pauseEvents(state) {
  const a = state.active
  if (!a || a.paused_at) return []
  const now = new Date()
  a.paused_at = iso(now)
  return [makeEvent("match_paused", { id: a.id, at: a.paused_at }, now)]
}

function resumeEvents(state) {
  const a = state.active
  if (!a || !a.paused_at) return []
  const now = new Date()
  a.paused_seconds = (a.paused_seconds || 0) + Math.max(0, Math.floor((now - parseTime(a.paused_at)) / 1000))
  a.paused_at = null
  return [makeEvent("match_resumed", { id: a.id, at: iso(now) }, now)]
}

/** Whether ending now must log an outcome (10 minutes or more counts, glossary: Win). */
function counts(active) {
  return elapsedSeconds(active) >= rules().match.min_win_minutes * 60
}

function finishEvents(state, active, outcome, note, completeTask) {
  const now = new Date()
  if (active.paused_at) {   // a paused match ends at its pause
    active.paused_seconds = (active.paused_seconds || 0) + Math.max(0, Math.floor((now - parseTime(active.paused_at)) / 1000))
    active.paused_at = null
  }
  if (!["shipped", "progress", "stuck"].includes(outcome)) outcome = "progress"
  if (completeTask && active.task_id) outcome = "shipped"   // section 4m
  const duration = Math.min(active.planned_minutes, Math.floor(elapsedSeconds(active, now) / 60))
  const data = {
    id: active.id, champion_id: active.champion_id, start_time: active.start_time, end_time: iso(now),
    duration_minutes: duration, planned_minutes: active.planned_minutes, task_id: active.task_id || null,
    deadline_id: null, is_warmup: !!active.is_warmup,
  }
  if ((active.paused_seconds || 0) >= 60) data.paused_minutes = Math.floor(active.paused_seconds / 60)
  data.outcome = outcome
  data.note = String(note || "").slice(0, 500)
  data.blocker_note = ""
  const events = [makeEvent("match_finished", data, now)]
  if (completeTask && active.task_id) events.push(makeEvent("task_completed", { id: active.task_id, done_at: iso(now) }, now))
  closeMatch(state, active)
  return { events: events, duration: duration, outcome: outcome }
}

function cancelEvents(state, active) {
  const now = new Date()
  const events = [makeEvent("match_canceled", { id: active.id, elapsed_minutes: Math.floor(elapsedSeconds(active, now) / 60) }, now)]
  closeMatch(state, active)
  return events
}

function closeMatch(state, active) {
  if (active.from_mac) state.handled.push(active.id)
  if (state.active && state.active.id === active.id) state.active = null
}

// ── Undo ────────────────────────────────────────────────────────────────────

/** The last action this phone logged that can still be undone, or null. */
function lastUndoable(state) {
  const r = (state.recent || []).filter(x => !x.undone)
  const last = r[r.length - 1]
  if (!last) return null
  const when = parseTime(last.at)
  return when && (new Date() - when) < rules().phone.undo_hours * 3600 * 1000 ? last : null
}

/** action_undone for each event of the action (the engine skips them; a finish takes its start). */
function undoEvents(state, entry) {
  entry.undone = true
  const now = new Date()
  return entry.ids.map(id => makeEvent("action_undone", { action_id: id }, now))
}

// ── Care, quests, capture ───────────────────────────────────────────────────

function careEvents(type) {
  return [makeEvent("care_action_logged", { id: newID("care"), action_type: type })]
}

function questDoneEvents(task) {
  const now = new Date()
  return [makeEvent("task_completed", { id: task.id, done_at: iso(now) }, now)]
}

/** Quick capture: raw text; the engine reads #tags and dates the same way as the Mac bar. */
function captureEvents(text) {
  text = String(text || "").trim().slice(0, 140)
  if (!text) return []
  return [makeEvent("task_created", { id: newID("t"), capture_text: text })]
}

/** Today's date as the engine counts days: local time, the day starting at day_start_hour (04:00). */
function logicalDay(now) {
  now = now || new Date()
  const d = new Date(now.getTime() - rules().day_start_hour * 3600 * 1000)
  const two = x => (x < 10 ? "0" : "") + x
  return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate())
}

/** The evening mood check: one face, 1 (very low) to 5 (great); a second one today replaces it. */
function moodEvents(value) {
  value = Math.round(Number(value))
  if (!(value >= 1 && value <= 5)) return []
  return [makeEvent("mood_logged", { date: logicalDay(), value: value })]
}

/**
 * Care types the phone offers: the ones you log by hand (rules.json care_manual). A recall break
 * counts when you finish a break, a planned rest day on its day: the Mac's engine refuses them by hand.
 */
function careTypes() {
  return rules().care_manual || []
}

// ── Formatting ──────────────────────────────────────────────────────────────

function clock(seconds) {
  seconds = Math.max(0, Math.floor(seconds))
  const h = Math.floor(seconds / 3600), m = Math.floor((seconds % 3600) / 60), s = seconds % 60
  const two = x => (x < 10 ? "0" : "") + x
  return h > 0 ? h + ":" + two(m) + ":" + two(s) : m + ":" + two(s)
}

module.exports = {
  BOOKMARK, DEVICE, config, t, iso, parseTime, newID, makeEvent, loadState, saveState, record, flush, folder,
  summary, endedElsewhere, idsIn, joined, plannedMinutes, elapsedSeconds, endDate, currentMatch, startEvents, pauseEvents,
  resumeEvents, counts, lastUndoable, undoEvents, finishEvents, cancelEvents, careEvents, questDoneEvents, captureEvents, moodEvents, logicalDay, careTypes, clock,
}
