// Runs a Scriptable script in Node with fake Scriptable APIs: one run of "Habit Arena.js" on the
// phone, at a set time, with set answers to its alerts. Used by phone/tests/test_phone.py.
//
//   node harness.js step.json   → prints {log, output, widget, notifications, error} as JSON
//
// step.json: {now, scripts, local, cloudDocs, bookmarks: {name: dir}, answers: [...],
//             input, query, widget: {family, param}, siri, notDownloaded: [paths], failWrite: bool}

const vm = require("vm")
const fs = require("fs")
const path = require("path")
const crypto = require("crypto")

const step = JSON.parse(fs.readFileSync(process.argv[2], "utf8"))
const NOW = new Date(step.now).getTime()
const log = []
const notifications = []
let output = null
let widget = null
const answers = (step.answers || []).slice()
const notDownloaded = new Set(step.notDownloaded || [])
const placeholders = new Set(step.placeholders || [])   // files iOS lists only as ".name.icloud"
function placeholderOf(p) {
  const d = path.dirname(p), n = path.basename(p)
  const m = /^\.(.+)\.icloud$/.exec(n)
  return m && placeholders.has(path.join(d, m[1])) ? path.join(d, m[1]) : null
}

class FakeDate extends Date {
  constructor(...a) { if (a.length === 0) super(NOW); else super(...a) }
  static now() { return NOW }
}

function makeFM(docs) {
  return {
    documentsDirectory: () => docs,
    joinPath: (a, b) => path.join(a, b),
    fileExists: p => {
      if (placeholders.has(p)) return false           // iOS shows only ".name.icloud"
      const ph = placeholderOf(p)
      if (ph) return !step.hidePlaceholder             // some folders show it only when listed
      return fs.existsSync(p)
    },
    listContents: d => {
      if (step.listFails) throw new Error("The folder could not be read.")
      return fs.readdirSync(d).map(n => placeholders.has(path.join(d, n)) ? "." + n + ".icloud" : n)
    },
    readString: p => {
      if (notDownloaded.has(p) || placeholders.has(p)) throw new Error("The file is not downloaded.")
      return fs.existsSync(p) ? fs.readFileSync(p, "utf8") : null
    },
    writeString: (p, s) => {
      if (step.failWrite && p.endsWith(".jsonl")) throw new Error("The file could not be saved.")
      fs.mkdirSync(path.dirname(p), { recursive: true })
      fs.writeFileSync(p, s)
    },
    bookmarkExists: n => !!(step.bookmarks || {})[n],
    bookmarkedPath: n => step.bookmarks[n],
    isFileStoredIniCloud: p => fs.existsSync(p) && !placeholders.has(p),
    isFileDownloaded: p => fs.existsSync(p) && !notDownloaded.has(p) && !placeholders.has(p),
    downloadFileFromiCloud: async p => {
      if (step.downloadFails) throw new Error("The download failed.")
      notDownloaded.delete(p)
      placeholders.delete(p)
    },
    createDirectory: (p) => fs.mkdirSync(p, { recursive: true }),
  }
}
const localFM = makeFM(step.local)
const cloudFM = makeFM(step.cloudDocs)

class Alert {
  constructor() { this.actions = []; this.fields = []; this.values = [] }
  addAction(x) { this.actions.push(x) }
  addDestructiveAction(x) { this.actions.push(x) }
  addCancelAction(x) { this.cancel = x }
  addTextField(p, v) { this.fields.push(v || "") }
  textFieldValue(i) { return this.values[i] != null ? this.values[i] : this.fields[i] }
  async present() { return this._answer() }
  async presentAlert() { return this._answer() }
  async presentSheet() { return this._answer() }
  _answer() {
    let a = answers.length ? answers.shift() : -1
    if (a && typeof a === "object") { this.values = [a.text]; a = a.index != null ? a.index : 0 }
    log.push({ alert: this.title, message: this.message || "", actions: this.actions, answer: a })
    return a
  }
}

class Notification {
  async schedule() { notifications.push({ op: "schedule", id: this.identifier, at: this.triggerDate && this.triggerDate.toISOString(), title: this.title, url: this.openURL }) }
  setTriggerDate(d) { this.triggerDate = d }
  static removePending(ids) { notifications.push({ op: "remove", ids: ids }) }
}

function element(kind, value) {
  const e = { kind: kind, value: value }
  for (const m of ["centerAlignText", "leftAlignText", "rightAlignText", "applyTimerStyle", "applyRelativeStyle", "rightAligned", "leftAligned", "centerAligned"]) {
    e[m] = () => { e[m + "Called"] = true }
  }
  return e
}
class ListWidget {
  constructor() { this.items = [] }
  addText(s) { const e = element("text", s); this.items.push(e); return e }
  addDate(d) { if (!(d instanceof Date) || isNaN(d)) throw new Error("addDate needs a date"); const e = element("date", d.toISOString()); this.items.push(e); return e }
  addSpacer(n) { this.items.push({ kind: "spacer", value: n }) }
  addStack() { const s = new ListWidget(); this.items.push({ kind: "stack", items: s.items }); s.layoutHorizontally = () => {}; s.layoutVertically = () => {}; return s }
  setPadding() {}
}
class UITable { constructor() { this.rows = [] } addRow(r) { this.rows.push(r) } async present() { log.push({ table: this.rows.map(r => r.cells.map(c => [c.value, c.sub])) }) } }
class UITableRow { constructor() { this.cells = [] } addText(a, b) { const c = element("cell", a); c.sub = b; this.cells.push(c); return c } }

const fontFn = new Proxy({}, { get: (_, name) => (size) => ({ font: name, size: size }) })

const context = {
  console: console,
  Date: FakeDate,
  Math: Math, JSON: JSON, String: String, Number: Number, Object: Object, Array: Array, Set: Set, Error: Error, isNaN: isNaN, Promise: Promise,
  FileManager: { local: () => localFM, iCloud: () => cloudFM },
  UUID: { string: () => crypto.randomUUID().toUpperCase() },
  Alert: Alert, Notification: Notification, ListWidget: ListWidget, UITable: UITable, UITableRow: UITableRow,
  Color: function (hex) { this.hex = hex },
  Font: fontFn,
  URLScheme: { forRunningScript: () => "scriptable:///run/Habit%20Arena" },
  Script: {
    name: () => "Habit Arena",
    setWidget: w => { widget = w },
    setShortcutOutput: s => { output = s },
    complete: () => {},
  },
  config: {
    runsInWidget: !!step.widget, widgetFamily: step.widget ? step.widget.family : null,
    runsWithSiri: !!step.siri, runsInApp: !step.widget && !step.siri, runsFromHomeScreen: false,
    runsInNotification: !!step.notification, runsInAccessoryWidget: !!(step.widget && /^accessory/.test(step.widget.family)),
  },
  args: {
    shortcutParameter: step.input || null,
    widgetParameter: step.widget ? step.widget.param || null : null,
    queryParameters: step.query || {},
  },
}
context.importModule = (name) => {
  const src = fs.readFileSync(path.join(step.scripts, name + ".js"), "utf8")
  const module = { exports: {} }
  vm.runInContext("(function (module) {\n" + src + "\n})", context)(module)
  return module.exports
}
vm.createContext(context)

;(async () => {
  let error = null
  try {
    const src = fs.readFileSync(path.join(step.scripts, "Habit Arena.js"), "utf8")
    await vm.runInContext("(async () => {\n" + src + "\n})()", context)
  } catch (e) { error = String(e && e.stack || e) }
  process.stdout.write(JSON.stringify({ log, output, widget, notifications, error, answersLeft: answers.length }))
})()
