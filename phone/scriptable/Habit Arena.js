// Habit Arena on the phone (Scriptable). Tap to run it; add it as a widget; or run it from
// Shortcuts and Siri with a text: "start", "start Reading", "pause", "resume", "finish progress",
// "cancel", "care workout_or_run", "mood 4", "capture Read chapter 3 #reading", "status".
// The core (events, outbox, iCloud) is "HA Core.js". Source: phone/scriptable in the repo.
// icon-color: deep-gray; icon-glyph: trophy;

const HA = importModule("HA Core")
const t = HA.t

const GOLD = new Color("#C8AA6E")
const INK = new Color("#F0E6D2")
const MUTED = new Color("#A09B8C")
const BG = new Color("#0E1525")
const NOTE_ID = "habit-arena-match-end"

// ── Small helpers ───────────────────────────────────────────────────────────

// From Siri, nothing can be shown: the answer goes back to Shortcuts as text.
let answered = false
async function say(title, message) {
  if (config.runsWithSiri) { answered = true; Script.setShortcutOutput([title, message].filter(Boolean).join(". ")); return }
  const a = new Alert()
  a.title = title
  if (message) a.message = message
  a.addCancelAction(t("ok"))
  await a.presentAlert()
}

/** A sheet of choices; returns the index, or -1 for Cancel. */
async function choose(title, options, message) {
  if (config.runsWithSiri) { await say(title, t("need_app")); return -1 }
  const a = new Alert()
  a.title = title
  if (message) a.message = message
  for (const o of options) a.addAction(o)
  a.addCancelAction(t("cancel"))
  return await a.presentSheet()
}

async function ask(title, placeholder, message) {
  if (config.runsWithSiri) return null
  const a = new Alert()
  a.title = title
  if (message) a.message = message
  a.addTextField(placeholder || "", "")
  a.addAction(t("save"))
  a.addCancelAction(t("cancel"))
  const i = await a.presentAlert()
  return i === -1 ? null : a.textFieldValue(0)
}

function synced(result) {
  if (result.ok) return t("saved")
  return t("waiting", { n: result.waiting, problem: result.problem || "" })
}

function activeChampions(sum) {
  return ((sum && sum.champions) || []).filter(c => !c.is_vitality && !c.is_benched)
}

function careLabel(type) { return HA.config().care_labels[type] || type }

function ago(date) {
  if (!date) return ""
  const min = Math.max(0, Math.round((Date.now() - date.getTime()) / 60000))
  if (min < 1) return t("just_now")
  if (min < 60) return t("min_ago", { n: min })
  const h = Math.round(min / 60)
  return h < 48 ? t("hours_ago", { n: h }) : t("days_ago", { n: Math.round(h / 24) })
}

// ── The match-end notification ──────────────────────────────────────────────

async function scheduleEnd(active) {
  Notification.removePending([NOTE_ID])
  const end = HA.endDate(active)
  if (!end || end <= new Date()) return
  const n = new Notification()
  n.identifier = NOTE_ID
  n.title = active.champion_name || t("match")
  n.body = t("times_up")
  n.sound = "complete"
  n.openURL = URLScheme.forRunningScript()   // a tap opens the script's menu: Finish is first
  n.setTriggerDate(end)
  await n.schedule()
}

function clearEnd() { Notification.removePending([NOTE_ID]) }

// ── Actions ─────────────────────────────────────────────────────────────────

async function startMatch(state, sum, championName) {
  if (!sum) return await say(t("no_summary_title"), t("no_summary"))
  const running = HA.currentMatch(state, sum)
  if (running) return await say(t("already_running"), running.champion_name || "")
  const champs = activeChampions(sum)
  if (champs.length === 0) return await say(t("no_champions"))
  let champ = null
  if (championName) {
    const want = championName.toLowerCase()
    champ = champs.find(c => c.name.toLowerCase() === want) || champs.find(c => c.name.toLowerCase().startsWith(want))
  }
  if (!champ) {
    const i = await choose(t("pick_champion"), champs.map(c => c.name + "  ·  " + (c.rank ? c.rank.display_name : "")))
    if (i < 0) return
    champ = champs[i]
  }
  const lengths = ["normal", "long", "warmup"]
  const li = await choose(champ.name, lengths.map(l => t("length_" + l, { min: HA.plannedMinutes(champ, l) })))
  if (li < 0) return
  let task = null
  const quests = ((sum.today_quests) || []).filter(q => q.champion_id === champ.id)
  if (quests.length > 0 && lengths[li] !== "warmup") {
    const qi = await choose(t("pick_quest"), [t("no_quest")].concat(quests.map(q => q.title)))
    if (qi < 0) return
    if (qi > 0) task = quests[qi - 1]
  }
  const result = await HA.record(state, HA.startEvents(state, champ, lengths[li], task))
  await scheduleEnd(state.active)
  if (!result.ok) await say(t("started"), synced(result))
}

async function pauseOrResume(state) {
  const a = state.active
  if (!a) return
  const events = a.paused_at ? HA.resumeEvents(state) : HA.pauseEvents(state)
  const result = await HA.record(state, events)
  if (state.active.paused_at) clearEnd(); else await scheduleEnd(state.active)
  if (!result.ok) await say(t("saved_here"), synced(result))
}

async function finishMatch(state, active, outcomeWord) {
  if (!HA.counts(active)) {
    const i = await choose(t("under_min_title", { min: HA.config().rules.match.min_win_minutes }), [t("end_without"), t("keep_playing")])
    if (i !== 0) return
    return await cancelMatch(state, active, true)
  }
  let outcome = outcomeWord
  if (!outcome) {
    const outs = ["shipped", "progress", "stuck"]
    const words = HA.config().outcomes
    const i = await choose(t("how_did_it_go"), outs.map(o => words[o] + "  ·  " + words[o + "_desc"]))
    if (i < 0) return
    outcome = outs[i]
  }
  let completeTask = false
  if (active.task_id && outcome === "shipped") {
    const i = await choose(t("quest_done_q", { title: active.task_title || t("the_quest") }), [t("yes_done"), t("not_yet")])
    completeTask = i === 0
  }
  let note = ""
  if (!outcomeWord) note = (await ask(t("note_title"), t("note_placeholder"))) || ""
  const out = HA.finishEvents(state, active, outcome, note, completeTask)
  const result = await HA.record(state, out.events, t("undo_match", { name: active.champion_name || t("match"), outcome: HA.config().outcomes[out.outcome] }))
  clearEnd()
  await say(t("logged_title"), t("logged", { outcome: HA.config().outcomes[out.outcome], n: out.duration }) + "\n" + synced(result))
}

async function cancelMatch(state, active, sure) {
  if (HA.counts(active)) return await finishMatch(state, active)
  if (!sure) {
    const i = await choose(t("cancel_q"), [t("end_without")])
    if (i !== 0) return
  }
  const result = await HA.record(state, HA.cancelEvents(state, active))
  clearEnd()
  if (!result.ok) await say(t("ended"), synced(result))
}

async function logCare(state, type) {
  if (!type) {
    const types = HA.careTypes()
    const pts = HA.config().rules.care_points
    const i = await choose(t("log_care"), types.map(k => careLabel(k) + "  ·  " + t("cp", { n: pts[k] })))
    if (i < 0) return
    type = types[i]
  }
  const aliases = HA.config().rules.care_aliases || {}
  type = aliases[String(type).toLowerCase()] || String(type)          // "run", "walk", "sleep" (rules.json)
  if (!HA.careTypes().includes(type)) {
    // The rest count by themselves (the Mac's engine refuses them by hand: checkManualCare).
    const known = HA.config().rules.care_points[type] != null
    return await say(known ? t("care_auto_" + type) : t("care_unknown"))
  }
  const result = await HA.record(state, HA.careEvents(type), careLabel(type))
  await say(t("care_logged", { what: careLabel(type) }), synced(result))
}

async function capture(state, text) {
  if (text == null) text = await ask(t("capture"), t("capture_placeholder"), t("capture_hint"))
  if (!text || !text.trim()) return
  const result = await HA.record(state, HA.captureEvents(text), t("undo_capture", { text: text.trim().slice(0, 40) }))
  await say(t("captured"), synced(result))
}

async function questDone(state, sum) {
  const quests = (sum && sum.today_quests) || []
  if (quests.length === 0) return await say(t("no_quests"))
  const done = new Set(state.done_quests || [])
  const open = quests.filter(q => !done.has(q.id))
  if (open.length === 0) return await say(t("no_quests"))
  const i = await choose(t("quest_done"), open.map(q => (q.is_main_quest ? "★ " : "") + q.title + "  ·  " + q.champion_name))
  if (i < 0) return
  state.done_quests = (state.done_quests || []).concat([open[i].id]).slice(-50)
  const result = await HA.record(state, HA.questDoneEvents(open[i]), t("undo_quest", { title: open[i].title.slice(0, 40) }))
  state.recent[state.recent.length - 1].quest_ids = [open[i].id]
  HA.saveState(state)
  await say(t("quest_marked"), synced(result))
}

async function logMood(state, value) {
  const names = HA.config().mood_names
  if (!value) {
    const faces = ["5", "4", "3", "2", "1"]
    const i = await choose(t("mood_q"), faces.map(f => t("mood_face_" + f) + "  " + names[f]))
    if (i < 0) return
    value = faces[i]
  }
  const events = HA.moodEvents(value)
  if (events.length === 0) return await say(t("mood_bad"))
  const result = await HA.record(state, events, t("undo_mood", { name: names[String(events[0].data.value)] }))
  await say(t("mood_saved"), synced(result))
}

async function showStats(state, sum) {
  const table = new UITable()
  table.showSeparators = true
  const head = new UITableRow()
  head.isHeader = true
  head.addText(t("stats_title"), sum ? t("updated", { when: ago(HA.parseTime(sum.generated_at)) }) : t("no_summary"))
  table.addRow(head)
  if (sum) {
    const row = (left, right) => { const r = new UITableRow(); r.addText(left); const c = r.addText(right); c.rightAligned(); table.addRow(r) }
    const daily = sum.daily_streak || {}
    row(t("daily_streak"), t("days", { n: daily.current || 0 }))
    row(t("weekly_streak"), t("weeks", { n: (sum.weekly_streak || {}).current || 0 }))
    if (sum.season && sum.season.week_number) row(t("season"), t("season_week", { week: sum.season.week_number, total: sum.season.total_weeks }))
    if (sum.focus) row(t("focus_today"), t("minutes", { n: sum.focus.today_minutes || 0 }))
    if (sum.balance) row(t("care_today"), t("cp_of", { n: sum.balance.today_cp || 0, cap: sum.balance.daily_cp_cap || 60 }))
    const done = new Set(state.done_quests || [])
    const quests = (sum.today_quests || []).filter(q => !done.has(q.id))
    if (quests.length > 0) {
      const h = new UITableRow()
      h.isHeader = true
      h.addText(t("quests_today"))
      table.addRow(h)
      for (const q of quests) {
        const r = new UITableRow()
        r.addText((q.is_main_quest ? "★ " : "") + q.title, q.champion_name)
        r.height = 52
        table.addRow(r)
      }
      const h2 = new UITableRow()
      h2.isHeader = true
      h2.addText(t("champions"))
      table.addRow(h2)
    }
    for (const c of activeChampions(sum)) {
      const r = new UITableRow()
      r.height = 60
      const cell = r.addText(c.name, (c.rank ? c.rank.display_name : "") + "  ·  " + t("lp_season", { n: c.season_lp || 0 }))
      cell.titleFont = Font.semiboldSystemFont(16)
      const w = r.addText(t("wins_week", { wins: c.wins_this_week || 0, goal: c.effective_weekly_goal || c.weekly_goal || 0 }))
      w.rightAligned()
      table.addRow(r)
    }
  }
  if (state.outbox.length > 0) {
    const r = new UITableRow()
    r.addText(t("waiting_short", { n: state.outbox.length }))
    table.addRow(r)
  }
  await table.present()
}

async function undoLast(state) {
  const last = HA.lastUndoable(state)
  if (!last) return await say(t("nothing_to_undo", { h: HA.config().rules.phone.undo_hours }))
  const i = await choose(t("undo_q", { what: last.label }), [t("undo_yes")])
  if (i !== 0) return
  const result = await HA.record(state, HA.undoEvents(state, last))
  if (state.done_quests) state.done_quests = state.done_quests.filter(id => !last.quest_ids || !last.quest_ids.includes(id))
  await say(t("undone", { what: last.label }), synced(result))
}

async function syncNow(state) {
  const result = await HA.flush(state)
  await say(t("sync"), result.ok ? t("all_saved") : synced(result))
}

/** The menu when you tap the script. */
async function menu(state, sum) {
  if (!HA.folder()) return await say(t("setup_title"), t("setup_body"))
  const running = HA.currentMatch(state, sum)
  const items = []
  let title = t("app_name")
  if (running) {
    const left = running.planned_minutes * 60 - HA.elapsedSeconds(running)
    title = (running.champion_name || t("match")) + ": " + (running.paused_at ? t("paused") : left >= 0 ? t("left", { time: HA.clock(left) }) : t("over_by", { time: HA.clock(-left) }))
    items.push(["finish", t("finish")])
    if (!running.from_mac) items.push(["pause", running.paused_at ? t("resume") : t("pause")])
    if (!HA.counts(running)) items.push(["cancel", t("end_without")])
    if (running.from_mac) items.push(["clear", t("clear_mac")])
  } else {
    items.push(["start", t("start")])
  }
  items.push(["care", t("log_care")], ["mood", t("mood")], ["capture", t("capture")], ["quest", t("quest_done")], ["stats", t("stats_title")])
  const last = HA.lastUndoable(state)
  if (last) items.push(["undo", t("undo", { what: last.label })])
  if (state.outbox.length > 0) items.push(["sync", t("sync_waiting", { n: state.outbox.length })])
  const message = running && running.from_mac ? t("mac_match") : (sum ? "" : t("no_summary"))
  const i = await choose(title, items.map(x => x[1]), message)
  if (i < 0) return
  await run(items[i][0], "", state, sum)
}

async function run(action, arg, state, sum) {
  const running = HA.currentMatch(state, sum)
  switch (action) {
    case "start": return await startMatch(state, sum, arg)
    case "pause": case "resume": return running && !running.from_mac ? await pauseOrResume(state) : await say(t("no_match"))
    case "finish": return running ? await finishMatch(state, running, ["shipped", "progress", "stuck"].includes(arg) ? arg : null) : await say(t("no_match"))
    case "cancel": return running ? await cancelMatch(state, running, false) : await say(t("no_match"))
    case "clear":
      if (running && running.from_mac) { state.ignored.push(running.id); HA.saveState(state) }
      return
    case "care": return await logCare(state, arg || null)
    case "mood": return await logMood(state, arg || null)
    case "capture": return await capture(state, arg || null)
    case "quest": return await questDone(state, sum)
    case "stats": return await showStats(state, sum)
    case "sync": return await syncNow(state)
    case "undo": return await undoLast(state)
    case "status": return status(state, sum)
  }
}

function status(state, sum) {
  const running = HA.currentMatch(state, sum)
  let s
  if (running) {
    const left = running.planned_minutes * 60 - HA.elapsedSeconds(running)
    s = (running.champion_name || t("match")) + ": " + (running.paused_at ? t("paused") : t("left", { time: HA.clock(Math.max(0, left)) }))
  } else {
    s = t("status_line", { n: sum ? ((sum.daily_streak || {}).current || 0) : 0 })
  }
  Script.setShortcutOutput(s)
  return s
}

// ── Widgets ─────────────────────────────────────────────────────────────────

function text(w, s, font, color) {
  const x = w.addText(s)
  x.font = font
  x.textColor = color || INK
  x.lineLimit = 1
  x.minimumScaleFactor = 0.6
  return x
}

function timerText(w, running, font) {
  if (running.paused_at) {
    const left = running.planned_minutes * 60 - HA.elapsedSeconds(running)
    return text(w, HA.clock(Math.max(0, left)), font, MUTED)   // the label under it says "Paused"
  }
  const d = w.addDate(HA.endDate(running))
  d.applyTimerStyle()
  d.font = font
  d.textColor = GOLD
  return d
}

function champLines(w, sum, max) {
  for (const c of activeChampions(sum).slice(0, max)) {
    text(w, c.name + "  ·  " + (c.rank ? c.rank.display_name : "") + "  ·  " + t("wins_week", { wins: c.wins_this_week || 0, goal: c.effective_weekly_goal || c.weekly_goal || 0 }), Font.systemFont(12))
  }
}

function questLines(w, state, sum, max) {
  const done = new Set(state.done_quests || [])
  const quests = (sum.today_quests || []).filter(q => !done.has(q.id)).slice(0, max)
  if (quests.length === 0) return
  w.addSpacer(12)
  text(w, t("quests_today").toUpperCase(), Font.semiboldSystemFont(11), GOLD)
  w.addSpacer(2)
  for (const q of quests) text(w, (q.is_main_quest ? "★ " : "· ") + q.title, Font.systemFont(12))
}

function widget(state, sum, family, param) {
  const running = HA.currentMatch(state, sum)
  const w = new ListWidget()
  w.url = URLScheme.forRunningScript()
  const daily = sum ? ((sum.daily_streak || {}).current || 0) : null

  if (family === "accessoryInline") {
    if (running && !running.paused_at) { const d = w.addDate(HA.endDate(running)); d.applyTimerStyle() }
    else w.addText(running ? t("paused") + " " + HA.clock(Math.max(0, running.planned_minutes * 60 - HA.elapsedSeconds(running))) : t("inline_streak", { n: daily || 0 }))
    return w
  }
  if (family === "accessoryCircular") {
    w.addAccessoryWidgetBackground = true
    if (running) timerText(w, running, Font.boldRoundedSystemFont(12)).centerAlignText()
    else { text(w, "🔥", Font.systemFont(14)).centerAlignText(); text(w, String(daily || 0), Font.boldRoundedSystemFont(16)).centerAlignText() }
    return w
  }
  if (family === "accessoryRectangular") {
    if (running) {
      text(w, running.champion_name || t("match"), Font.semiboldSystemFont(13))
      timerText(w, running, Font.boldRoundedSystemFont(20))
    } else {
      text(w, t("app_name"), Font.semiboldSystemFont(13))
      text(w, "🔥 " + t("days", { n: daily || 0 }), Font.boldRoundedSystemFont(18))
    }
    if (state.outbox.length > 0) text(w, t("waiting_short", { n: state.outbox.length }), Font.systemFont(10), MUTED)
    return w
  }

  w.backgroundColor = BG
  w.setPadding(14, 14, 14, 14)
  const showTimer = running && param !== "stats"
  if (showTimer) {
    text(w, (running.champion_name || t("match")).toUpperCase(), Font.semiboldSystemFont(12), MUTED)
    w.addSpacer(4)
    timerText(w, running, Font.boldRoundedSystemFont(family === "small" ? 30 : 40))
    w.addSpacer(2)
    const over = !running.paused_at && HA.endDate(running) <= new Date()   // the timer counts on past the plan
    text(w, running.paused_at ? t("tap_resume") : over ? t("over_label") : t("left_label"), Font.systemFont(11), over ? GOLD : MUTED)
    if (running.task_title) { w.addSpacer(6); text(w, running.task_title, Font.systemFont(12)) }
    if (family === "large" && sum) { w.addSpacer(14); champLines(w, sum, 4) }
    w.addSpacer()
  } else {
    text(w, t("app_name").toUpperCase(), Font.semiboldSystemFont(11), GOLD)
    w.addSpacer(6)
    text(w, "🔥 " + (daily == null ? "–" : String(daily)), Font.boldRoundedSystemFont(family === "small" ? 34 : 30))
    text(w, t("daily_streak"), Font.systemFont(11), MUTED)
    if (family !== "small" && sum) {
      w.addSpacer(6)
      champLines(w, sum, family === "large" ? 6 : 3)
    }
    if (family === "large" && sum) questLines(w, state, sum, 4)
    w.addSpacer()
    if (!running && family === "small") text(w, t("tap_start"), Font.systemFont(11), MUTED)
  }
  if (state.outbox.length > 0) text(w, t("waiting_short", { n: state.outbox.length }), Font.systemFont(10), MUTED)
  else if (sum) text(w, t("updated", { when: ago(HA.parseTime(sum.generated_at)) }), Font.systemFont(10), MUTED)
  // Redraw when the timer ends, or after a while for fresh numbers (rules.json phone).
  const end = running ? HA.endDate(running) : null
  w.refreshAfterDate = end && end > new Date() ? end : new Date(Date.now() + HA.config().rules.phone.widget_refresh_minutes * 60 * 1000)
  return w
}

// ── Main ────────────────────────────────────────────────────────────────────

const state = HA.loadState()
if (state.outbox.length > 0) await HA.flush(state)   // anything left from before
const sum = await HA.summary()
if (state.active && await HA.endedElsewhere(state.active)) {   // finished on the Mac
  state.active = null
  HA.saveState(state)
  clearEnd()
}

if (config.runsInWidget) {
  Script.setWidget(widget(state, sum, config.widgetFamily, args.widgetParameter))
} else {
  // From Shortcuts or Siri: a text like "finish progress"; from a URL: ?action=finish&arg=progress.
  let input = args.shortcutParameter || (args.queryParameters && args.queryParameters.action
    ? args.queryParameters.action + " " + (args.queryParameters.arg || "") : null)
  if (typeof input === "object" && input) input = input.action ? input.action + " " + (input.arg || "") : null
  if (input && String(input).trim()) {
    const words = String(input).trim().split(/\s+/)
    const action = words.shift().toLowerCase()
    await run(action, words.join(" "), state, sum)
    if (action !== "status" && !answered) status(HA.loadState(), sum)
  } else if (!config.runsWithSiri && !config.runsInNotification) {
    await menu(state, sum)
  }
}
Script.complete()
