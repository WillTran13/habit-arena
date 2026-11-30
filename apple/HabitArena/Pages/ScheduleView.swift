// Schedule (static/js/views/schedule.js): your work shifts, two weeks at a time. You edit a
// draft; the engine previews bedtime, sleep, prime hours and the healthy-week check while you
// edit; Save writes the whole draft as one undoable action. Suggestions never change a shift.

import ArenaCore
import SwiftUI

let SHIFT_TYPES = ["am", "pm", "full", "off"]

// MARK: - The draft (kept in pageData, so it survives moving between weeks and pages)

extension AppModel {
    var scheduleDraft: JSONObject { pageData["schedule_draft"]?.object ?? JSONObject() }
    var scheduleDraftCount: Int { scheduleDraft.count }

    func draftList(_ draft: JSONObject) -> [JSON] {
        draft.pairs.map { date, d in
            var day: JSON = ["date": .string(date)]
            for (k, v) in d.objectValue.pairs { day[k] = v }
            return day
        }
    }

    /// loadSchedule() in schedule.js: the saved weeks, then the draft on top.
    func loadSchedule(_ week: String? = nil) async {
        guard let e = engine else { return }
        let w = week ?? pageData["schedule_week"]?.string ?? state.at("now.week_start").str
        guard let saved = try? await e.schedule(w) else { return }
        pageData["wellbeing"] = (try? await e.wellbeing(w)) ?? .null
        var map = JSONObject()
        for d in saved["days"].list { map[d["date"].str] = d }
        pageData["schedule_saved"] = .object(map)
        pageData["schedule_week"] = saved["week_start"]
        pageData["schedule_times"] = .null
        if scheduleDraftCount > 0 { await previewSchedule() } else { pageData["schedule"] = saved }
    }

    /// Ask the engine for the two weeks with the draft on top. Nothing is saved.
    func previewSchedule() async {
        guard let e = engine else { return }
        let week = pageData["schedule_week"]?.string
        let days = draftList(scheduleDraft)
        if days.isEmpty {
            pageData["schedule"] = (try? await e.schedule(week)) ?? .null
        } else {
            let res = await e.perform("/api/schedule/preview", ["week_start": JSON(week), "days": .array(days)])
            if res.status == 200 { pageData["schedule"] = res.body }
        }
    }

    /// setDraftDay() in schedule.js: a change back to the saved value drops out of the draft.
    func setDraftDay(_ date: String, _ change: JSON) {
        let saved = pageData["schedule_saved"]?[date] ?? .null
        let defaults = pageData["schedule"]?["defaults"] ?? .null
        var draft = scheduleDraft
        var same = false
        if saved.on {
            let type = change["type"].str
            if type == "unset" { same = !saved["is_set"].on }
            else if type == "off" { same = saved["is_set"].on && saved["type"].str == "off" }
            else {
                let start = change["start"].on ? change["start"].str : defaults[type]["start"].str
                let end = change["end"].on ? change["end"].str : defaults[type]["end"].str
                same = saved["is_set"].on && saved["type"].str == type && saved["start"].str == start && saved["end"].str == end
            }
        }
        draft[date] = same ? nil : change
        pageData["schedule_draft"] = .object(draft)
    }

    func clearScheduleDraft() { pageData["schedule_draft"] = .object(JSONObject()); pageData["schedule_times"] = .null }

    /// A schedule write that touches a day before today asks first (November 30, 2026), so a stray
    /// click never changes the record of a day that has passed. Today and later days write at once.
    func confirmPastSchedule(_ dates: [String], then write: @escaping () async -> Void) async {
        let past = Set(dates.filter { !$0.isEmpty && $0 < today }).sorted()
        guard !past.isEmpty else { await write(); return }
        let names = past.map { "\(Fmt.weekdayName($0).prefix(3)) \(Fmt.shortDate($0))" }.joined(separator: ", ")
        confirm(title: t("schedule.past.title"), body: t(past.count == 1 ? "schedule.past.body_one" : "schedule.past.body", ["days": names]),
                confirm: t("schedule.past.confirm"), onYes: write)
    }
}

// MARK: - Page

struct ScheduleView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let data = model.pageData["schedule"] ?? .null
        VStack(alignment: .leading, spacing: 0) {
            PageHead(title: model.t("schedule.title"), sub: model.t("schedule.subtitle"))
            if !data["days"].on {
                ProgressView().padding(.top, 20)
            } else {
                let days = data["days"].list
                let weeks = [Array(days.prefix(7)), Array(days.dropFirst(7).prefix(7))]
                let n = model.scheduleDraftCount
                bar(weeks, n)
                ForEach(0..<2, id: \.self) { i in
                    if !weeks[i].isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            SectionHead(title: weekName(weeks[i])) {
                                if i == 1 {
                                    Button { Task { await copyWeek(days) } } label: { HStack { Image(systemName: "doc.on.doc"); Text(model.t("schedule.copy_prev")) } }
                                        .arenaButton(.ghost, .sm).writes(model)
                                }
                            }
                            HStack(alignment: .top, spacing: 8) {
                                ForEach(weeks[i], id: \.self["date"].str) { d in DayCell(d: d) }
                            }
                            if data["health"][i].on {
                                HealthPanel(h: data["health"][i], blocked: n > 0, apply: { id in await applySuggestions(data["health"][i], id) },
                                            reload: { await model.loadSchedule() })
                                    .padding(.top, 14)
                            }
                            // The first week's wellbeing: sleep, load, recovery, mood, and the recent weeks.
                            if i == 0, let wb = model.pageData["wellbeing"], wb["week_start"].str == weeks[0].first?["date"].str {
                                WellbeingPanel(w: wb).padding(.top, 14)
                            }
                        }
                        .padding(.top, 30)
                    }
                }
                Text("\(model.t("schedule.how", ["h": model.state.at("settings.sleep_target_hours")])) \(model.t("schedule.not_set_hint"))")
                    .font(.body(12.5)).foregroundStyle(p.faint.color).frame(maxWidth: 640, alignment: .leading).padding(.top, 22)
            }
        }
        .task { await model.loadSchedule() }
    }

    private func bar(_ weeks: [[JSON]], _ n: Int) -> some View {
        HStack(spacing: 8) {
            IconButton(symbol: "chevron.left", label: model.t("schedule.prev")) { shift(-1) }
            IconButton(symbol: "chevron.right", label: model.t("schedule.next")) { shift(1) }
            Text("\(Fmt.shortDate(weeks[0].first?["date"].str ?? "")) – \(Fmt.shortDate(weeks[1].last?["date"].str ?? ""))")
                .font(.body(13.5)).monospacedDigit().foregroundStyle(p.slate.color)
            Spacer()
            if n > 0 {
                Chip(n == 1 ? model.t("schedule.unsaved_one") : model.t("schedule.unsaved", ["n": n]), tone: .warn)
                Button(model.t("schedule.discard")) { Task { model.clearScheduleDraft(); await model.previewSchedule() } }.arenaButton(.ghost, .sm)
            }
            Button { Task { await save() } } label: { HStack { Image(systemName: "checkmark"); Text(model.t("schedule.save_week")) } }
                .arenaButton(.gold, .sm).disabled(n == 0).keyboardShortcut("s", modifiers: .command).writes(model)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(p.lacquer.color(0.7), in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.line, lineWidth: 1))
    }

    private func weekName(_ w: [JSON]) -> String {
        let first = w.first?["date"].str ?? ""
        let thisWeek = model.state.at("now.week_start").str
        if first == thisWeek { return model.t("schedule.this_week") }
        if first == Fmt.addDays(thisWeek, 7) { return model.t("schedule.next_week") }
        return model.t("schedule.week_of", ["date": Fmt.shortDate(first)])
    }

    private func shift(_ weeks: Int) {
        let week = model.pageData["schedule_week"]?.string ?? model.state.at("now.week_start").str
        Task { await model.loadSchedule(Fmt.addDays(week, 7 * weeks)) }
    }

    private func copyWeek(_ days: [JSON]) async {
        guard days.count >= 14 else { return }
        for i in 0..<7 {
            let src = days[i]
            let dst = days[i + 7]["date"].str
            if !src["is_set"].on { model.setDraftDay(dst, ["type": "unset"]) }
            else if src["custom"].on { model.setDraftDay(dst, ["type": src["type"], "start": src["start"], "end": src["end"]]) }
            else { model.setDraftDay(dst, ["type": src["type"]]) }
        }
        await model.previewSchedule()
        model.toast(model.t("schedule.copied"))
    }

    private func save() async {
        let days = model.draftList(model.scheduleDraft)
        if days.isEmpty { model.toast(model.t("schedule.nothing")); return }
        await model.confirmPastSchedule(days.map { $0["date"].str }) { await write(days) }
    }

    private func write(_ days: [JSON]) async {
        guard let r = await model.post("/api/schedule/week", ["week_start": JSON(model.pageData["schedule_week"]?.string), "days": .array(days)]) else { return }
        model.clearScheduleDraft()
        await model.loadSchedule()
        model.toast(model.t("schedule.saved"), undo: r["action"]["id"].string)
    }

    private func applySuggestions(_ h: JSON, _ id: String?) async {
        let picked = h["suggestions"].list.filter { id == nil || $0["id"].str == id }
        guard !picked.isEmpty else { return }
        let items: [JSON] = picked.map { ["kind": $0["kind"], "date": $0["date"]] }
        await model.confirmPastSchedule(items.map { $0["date"].str }) {
            guard let r = await model.post("/api/schedule/apply", ["items": .array(items)]) else { return }
            await model.loadSchedule()
            model.toast(model.t("schedule.health.applied"), undo: r["action"]["id"].string)
        }
    }
}

/// One day: the four shift buttons, the times (click to change them), bedtime and sleep, the
/// prime hours, and a Busy or Rest chip.
struct DayCell: View {
    var d: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let date = d["date"].str
        let today = date == model.today
        let draft = model.scheduleDraft.has(date)
        let work = d["type"].str != "off"
        let editing = model.pageData["schedule_times"]?.string == date
        let busy = model.pageData["schedule"]?["busy"][date] ?? .null
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(Fmt.weekdayName(date).prefix(3)).font(.body(13, .semibold)).foregroundStyle(today ? p.goldHi.color : p.ivory.color)
                Spacer()
                Text(Fmt.shortDate(date)).font(.body(12)).monospacedDigit().foregroundStyle(p.faint.color)
            }
            // The four shift types, as a tight 2 x 2 grid.
            Grid(horizontalSpacing: 3, verticalSpacing: 3) {
                GridRow { typeButton("am"); typeButton("pm") }
                GridRow { typeButton("full"); typeButton("off") }
            }
            Group {
                if work && d["is_set"].on {
                    if editing {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                TimeText(value: d["start"].str) { v in commitTimes(start: v, end: nil) }
                                TimeText(value: d["end"].str) { v in commitTimes(start: nil, end: v) }
                            }
                            if d["custom"].on {
                                Button(model.t("schedule.reset_times")) {
                                    Task { model.setDraftDay(date, ["type": d["type"]]); model.pageData["schedule_times"] = .null; await model.previewSchedule() }
                                }.arenaButton(.ghost, .sm)
                            }
                        }
                    } else {
                        Button { model.pageData["schedule_times"] = .string(date) } label: {
                            HStack(spacing: 4) {
                                Text("\(d["start"].str)–\(d["end"].str)").monospacedDigit()
                                if d["custom"].on { Image(systemName: "pencil").font(.system(size: 9)).foregroundStyle(p.gold.color) }
                            }
                        }
                        .buttonStyle(.plain).font(.body(12.5, .medium)).foregroundStyle(p.ivory.color)
                        .help(d["custom"].on ? model.t("schedule.own_times") : model.t("common.edit"))
                        .writes(model)
                    }
                } else if work {
                    Text(model.t("schedule.not_set")).font(.body(12.5)).foregroundStyle(p.faint.color)
                } else {
                    Text(d["is_set"].on ? model.t("schedule.types_long.off") : model.t("schedule.not_set")).font(.body(12.5)).foregroundStyle(p.faint.color)
                }
            }
            .frame(minHeight: 22, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) { Image(systemName: "moon").font(.system(size: 10)); Text(model.t("schedule.bed", ["time": d["bedtime"].str])) }
                Text(model.t("schedule.sleep", ["h": fmtHours(d["sleep_after"].n)])).foregroundStyle(d["short_after"].on ? p.amberInk : p.slate.color)
            }
            .font(.body(11.5)).foregroundStyle(p.slate.color)
            Text(d["prime"].on ? model.t("schedule.prime", ["start": d["prime"]["start"].str, "end": d["prime"]["end"].str]) : model.t("schedule.no_prime"))
                .font(.body(11.5)).foregroundStyle(d["prime"].on ? p.gold.color : p.faint.color)
            if !busy.isNull {
                if busy.str.lowercased() == "rest" { Chip(tone: .good) { Image(systemName: "leaf"); Text(model.t("schedule.rest_chip")) } }
                else { Chip(model.t("schedule.busy_chip", ["reason": model.busyReason(busy.str)])) }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(d["is_set"].on ? p.lacquer.color : p.lacquer.color(0.45), in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(draft ? p.amber.color(0.6) : today ? p.lineStrong : p.lineSoft,
                                                                style: StrokeStyle(lineWidth: 1, dash: draft ? [4, 3] : [])))
        .opacity(d["is_set"].on ? 1 : 0.85)
    }

    private func typeButton(_ ty: String) -> some View {
        let on = d["is_set"].on && d["type"].str == ty
        return Button {
            Task {
                let date = d["date"].str
                if on { return }
                model.setDraftDay(date, ["type": .string(ty)])
                if model.pageData["schedule_times"]?.string == date && ty == "off" { model.pageData["schedule_times"] = .null }
                await model.previewSchedule()
            }
        } label: {
            Text(model.t("schedule.types.\(ty)")).font(.body(11.5, .medium)).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity).frame(height: 24)
                .foregroundStyle(on ? p.goldInk.color : p.slate.color)
                .background(on ? AnyShapeStyle(p.gold.color) : AnyShapeStyle(p.well.color), in: RoundedRectangle(cornerRadius: 3))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.95))
        .accessibilityAddTraits(on ? .isSelected : [])
        .writes(model)
    }

    private func commitTimes(start s: String?, end e: String?) {
        let st = s ?? d["start"].str, en = e ?? d["end"].str
        guard !st.isEmpty, !en.isEmpty else { return }
        Task { model.setDraftDay(d["date"].str, ["type": d["type"], "start": .string(st), "end": .string(en)]); await model.previewSchedule() }
    }
}

func fmtHours(_ h: Double) -> String { h == h.rounded() ? String(Int(h)) : String(format: "%.1f", h) }

/// "HH:MM" text that commits on Return or when focus leaves, like the web's change event.
struct TimeText: View {
    var value: String
    var width: CGFloat = 64
    var commit: (String) -> Void
    @State var text = ""
    @FocusState private var focused: Bool
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    var body: some View {
        if snap { SnapField(text: value.isEmpty ? "00:00" : value, dim: value.isEmpty, width: width, height: 28, align: .center) } else { field }
    }
    private var field: some View {
        TextField("", text: $text, prompt: Text("00:00").foregroundStyle(p.placeholder.color))
            .textFieldStyle(.plain).font(.body(13)).monospacedDigit().multilineTextAlignment(.center)
            .foregroundStyle(p.ivory.color)
            .frame(width: width, height: 28)
            .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(focused ? p.gold.color : p.ivory.color(0.1), lineWidth: 1))
            .focused($focused)
            .onAppear { text = value }
            .onChange(of: value) { _, v in if !focused { text = v } }
            .onSubmit { send() }
            .onChange(of: focused) { _, f in if !f { send() } }
    }
    private func send() {
        guard let t = TimeText.clean(text) else { text = value; return }
        text = t
        if t != value { commit(t) }
    }
    /// "7:5" or "0705" are not times; "7:05" becomes "07:05".
    static func clean(_ s: String) -> String? {
        let parts = s.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]), parts[1].count == 2, (0...23).contains(h), (0...59).contains(m) else { return nil }
        return String(format: "%02d:%02d", h, m)
    }
}

/// A number that commits on Return or when focus leaves, clamped like the web (min to max).
struct NumberText: View {
    var value: Int
    var range: ClosedRange<Int>
    var width: CGFloat = 80
    var commit: (Int) -> Void
    @State var text = ""
    @FocusState private var focused: Bool
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    var body: some View {
        if snap { SnapField(text: String(value), width: width, height: 32, align: .trailing) } else { field }
    }
    private var field: some View {
        TextField("", text: $text)
            .textFieldStyle(.plain).font(.body(13.5)).monospacedDigit().multilineTextAlignment(.trailing)
            .foregroundStyle(p.ivory.color)
            .padding(.horizontal, 10)
            .frame(width: width, height: 32)
            .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(focused ? p.gold.color : p.ivory.color(0.1), lineWidth: 1))
            .focused($focused)
            .onAppear { text = String(value) }
            .onChange(of: value) { _, v in if !focused { text = String(v) } }
            .onSubmit { send() }
            .onChange(of: focused) { _, f in if !f { send() } }
    }
    private func send() {
        let n = max(range.lowerBound, min(range.upperBound, Int(text.trimmingCharacters(in: .whitespaces)) ?? 0))
        text = String(n)
        if n != value { commit(n) }
    }
}

// MARK: - The healthy-week check (Schedule and the Weekly Checkup)

struct HealthPanel: View {
    var h: JSON
    var blocked: Bool
    var apply: (String?) async -> Void
    /// Reloads the week after the rest day changes (the Schedule page or the Checkup).
    var reload: () async -> Void = {}
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let status = h["status"].str
        let sug = h["suggestions"].list
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: status == "fix" ? "info.circle" : "checkmark.circle").foregroundStyle(status == "fix" ? p.amber.color : p.sage.color)
                Text(title(status)).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(lines().enumerated()), id: \.offset) { _, l in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: l.state == "ok" ? "checkmark" : l.symbol).font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(l.state == "ok" ? p.sage.color : l.state == "bad" ? p.amber.color : p.faint.color)
                            .frame(width: 14).padding(.top, 2)
                        Text.join(Text(l.text), Text(l.tail.isEmpty ? "" : "  \(l.tail)").foregroundStyle(p.faint.color))
                            .font(.body(13)).foregroundStyle(l.state == "note" ? p.slate.color : p.ivory.color)
                    }
                }
            }
            if h["rest_plan"]["days"].list.count == 7 {
                RestDayPicker(plan: h["rest_plan"], blocked: blocked, reload: reload)
            }
            if !sug.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(model.t("schedule.health.suggest_title")).font(.body(12.5, .semibold)).foregroundStyle(p.gold.color)
                        Spacer()
                        if sug.count > 1 {
                            Button { Task { await apply(nil) } } label: { HStack { Image(systemName: "checkmark"); Text(model.t("schedule.health.apply_all")) } }
                                .arenaButton(.gold, .sm).disabled(blocked).writes(model)
                        }
                    }
                    Text(blocked ? model.t("schedule.health.save_first") : model.t("schedule.health.suggest_note")).font(.body(12.5)).foregroundStyle(p.faint.color)
                    ForEach(sug, id: \.self["id"].str) { x in
                        HStack(spacing: 10) {
                            Image(systemName: x["kind"].str == "rest" ? "leaf" : "shield").foregroundStyle(p.gold.color)
                            Text(suggestionText(x)).font(.body(13)).foregroundStyle(p.ivory.color)
                            Spacer()
                            Button(model.t("schedule.health.apply")) { Task { await apply(x["id"].str) } }.arenaButton(.plain, .sm).disabled(blocked).writes(model)
                        }
                    }
                }
                .padding(12)
                .background(p.well.color(0.6), in: RoundedRectangle(cornerRadius: 3))
            }
        }
        .padding(16)
        .background(p.lacquer.color(0.7), in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(status == "fix" ? p.amber.color(0.4) : status == "healthy" ? p.sage.color(0.35) : p.line, lineWidth: 1))
    }

    private func title(_ status: String) -> String {
        if status == "healthy" { return model.t("schedule.health.healthy") }
        if status == "planned" { return h.at("sleep.nights").list.isEmpty ? model.t("schedule.health.nothing_left") : model.t("schedule.health.planned") }
        return h["to_fix"].i == 1 ? model.t("schedule.health.fix_one") : model.t("schedule.health.fix_many", ["n": h["to_fix"].i])
    }

    private struct Line { var state: String; var symbol: String; var text: String; var tail = "" }

    private func dayName(_ iso: String) -> String { "\(Fmt.weekdayName(iso).prefix(3)) \(Fmt.shortDate(iso))" }

    private func lines() -> [Line] {
        var out: [Line] = []
        let sleep = h["sleep"], rest = h["rest"]
        if sleep["ok"].on { out.append(Line(state: "ok", symbol: "moon", text: model.t("schedule.health.sleep_ok", ["h": sleep["target"]]))) }
        for n in sleep["nights"].list {
            let state = n["handled"].on ? "ok" : n["past"].on ? "note" : "bad"
            let tail = n["handled"].on ? model.t("schedule.health.handled") : n["past"].on ? model.t("schedule.health.past") : ""
            out.append(Line(state: state, symbol: "moon", text: model.t("schedule.health.short", ["day": dayName(n["date"].str), "bed": n["bedtime"].str, "wake": n["wake"].str, "hours": fmtHours(n["hours"].n)]), tail: tail))
        }
        if !rest["planned"].list.isEmpty { out.append(Line(state: "ok", symbol: "leaf", text: model.t("schedule.health.rest_planned", ["days": rest["planned"].list.map { dayName($0.str) }.joined(separator: ", ")]))) }
        else if !rest["done"].list.isEmpty { out.append(Line(state: "ok", symbol: "leaf", text: model.t("schedule.health.rest_done", ["days": rest["done"].list.map { dayName($0.str) }.joined(separator: ", ")]))) }
        else { out.append(Line(state: "bad", symbol: "leaf", text: model.t("schedule.health.rest_missing"))) }
        let unset = h["unset"].list.count
        if unset > 0 { out.append(Line(state: "note", symbol: "info.circle", text: unset == 1 ? model.t("schedule.health.unset_one") : model.t("schedule.health.unset_many", ["n": unset]))) }
        return out
    }

    private func suggestionText(_ x: JSON) -> String {
        let vars: [String: Any] = ["day": dayName(x["date"].str), "hours": x["hours"].isNull ? "" : fmtHours(x["hours"].n),
                                   "n": x["n"].i, "from": fmtHours(x["from"].n), "to": fmtHours(x["to"].n), "title": x["title"].str]
        return x["kind"].str == "rest" ? model.t("schedule.health.rest_\(x["why"].str)", vars) : model.t("schedule.health.busy_short_night", vars)
    }
}

// MARK: - Choose your rest day

/// One rest day a week (a day with no matches): the 7 days, each rated by the rest planner
/// (Rest.swift in the engine). Click a day to make it the rest day; a rest day planned on
/// another day still ahead moves there. Click the rest day to clear it. The planner's pick has
/// a gold ring; a day a deadline needs is locked, and so is a past day.
struct RestDayPicker: View {
    var plan: JSON
    var blocked = false
    var reload: () async -> Void = {}
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let days = plan["days"].list
        if days.count == 7 {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "leaf").foregroundStyle(p.sage.color)
                    Text(model.t("schedule.rest_pick.title")).font(.body(12.5, .semibold)).foregroundStyle(p.ivory.color)
                }
                Text(model.t("schedule.rest_pick.hint")).font(.body(12)).foregroundStyle(p.faint.color)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    ForEach(days, id: \.self["date"].str) { d in chip(d, best: plan["best"].str) }
                }
            }
            .padding(12)
            .background(p.well.color(0.45), in: RoundedRectangle(cornerRadius: 3))
        }
    }

    private func chip(_ d: JSON, best: String) -> some View {
        let date = d["date"].str
        let rating = d["rating"].str
        let planned = d["planned"].on
        let rested = d["rested"].on   // a past day with no matches: rested already
        let open = !blocked && (d["can_rest"].on || planned)
        let isBest = date == best && !planned
        return Button { Task { await pick(d) } } label: {
            VStack(spacing: 4) {
                Text(Fmt.weekdayName(date).prefix(3)).font(.body(12, .semibold))
                    .foregroundStyle(planned ? p.sageInk : isBest ? p.goldHi.color : p.ivory.color)
                Text(Fmt.shortDate(date)).font(.body(10.5)).monospacedDigit().foregroundStyle(p.faint.color)
                Image(systemName: planned ? "leaf.fill" : rested ? "leaf" : symbol(rating)).font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(planned || rested ? p.sage.color : tint(rating))
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(planned ? p.sage.color(0.18) : p.lacquer.color(0.7), in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(isBest ? p.gold.color : planned ? p.sage.color(0.8) : p.line,
                                                                     lineWidth: isBest || planned ? 1.5 : 1))
            .opacity(open ? 1 : 0.45)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.95))
        .disabled(!open)
        .help(helpText(d))
        .accessibilityLabel("\(Fmt.weekdayName(date)) \(Fmt.shortDate(date)): \(helpText(d))")
        .writes(model)
    }

    private func symbol(_ rating: String) -> String {
        switch rating {
        case "best": "star.fill"
        case "good": "circle.fill"
        case "ok": "circle"
        case "costly": "exclamationmark.circle"
        case "blocked": "lock.fill"
        default: "minus"
        }
    }

    private func tint(_ rating: String) -> Color {
        switch rating {
        case "best": p.gold.color
        case "good": p.sage.color
        case "costly": p.amber.color
        default: p.faint.color
        }
    }

    /// The rating and its reasons, in words.
    private func helpText(_ d: JSON) -> String {
        if d["planned"].on { return model.t("schedule.rest_pick.current") }
        if d["rested"].on { return model.t("schedule.rest_pick.rested") }
        let rating = d["rating"].str
        var lines = [model.t("schedule.rest_pick.\(rating)", ["title": d["blocked"].str])]
        for w in d["why"].list where w["code"].str != "deadline" {
            lines.append(model.t("schedule.rest_pick.why_\(w["code"].str)",
                                 ["hours": fmtHours(w["hours"].n), "n": w["n"].i, "from": fmtHours(w["from"].n),
                                  "to": fmtHours(w["to"].n), "title": w["title"].str]))
        }
        if d["strain"].n > 0 { lines.append(model.t("schedule.rest_pick.strain", ["h": fmtHours(d["strain"].n)])) }
        return lines.joined(separator: "\n")
    }

    private func pick(_ d: JSON) async {
        let date = d["date"].str
        let day = "\(Fmt.weekdayName(date).prefix(3)) \(Fmt.shortDate(date))"
        await model.confirmPastSchedule([date]) {
            if d["planned"].on {
                guard let r = await model.post("/api/rest-day/clear", ["date": .string(date)]) else { return }
                model.toast(model.t("schedule.rest_pick.done_clear"), undo: r["action"]["id"].string)
            } else {
                guard let r = await model.post("/api/rest-day/set", ["date": .string(date)]) else { return }
                let moved = !r["moved_from"].list.isEmpty
                model.toast(model.t(moved ? "schedule.rest_pick.done_moved" : "schedule.rest_pick.done_set", ["day": day]), undo: r["action"]["id"].string)
            }
            await reload()
        }
    }
}
