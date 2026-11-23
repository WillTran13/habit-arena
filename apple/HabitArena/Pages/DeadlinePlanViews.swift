// The deadline forecast, the what-if check and editing in place (the engine:
// Planning/DeadlinePlan.swift).
//  - RestWhatIfStrip: the next 14 days, each rated safe to rest, tight or late.
//  - ForecastLine: when each deadline gets done at today's room, on the card.
//  - DueDateButton: change the due date in a popover that previews the forecast first.
//  - InlineEdit: rename a deadline or set its next step right on the card.
//  - StepsBox: the deadline's steps (quests), and splitting it into steps.

import ArenaCore
import SwiftUI

/// The plan changes when deadlines, Busy days, shifts or the day change.
struct DeadlinePlanKey: Equatable {
    var deadlines: JSON
    var busy: JSON
    var shifts: JSON
    var day: String
}

struct RestWhatIfStrip: View {
    var plan: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var asking: String?

    var body: some View {
        let days = plan["days"].list
        let open = !plan["deadlines"].list.isEmpty
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: model.t("deadlines.whatif.title")) {
                Text(open ? model.t("deadlines.whatif.hint") : model.t("deadlines.whatif.none")).font(.body(13)).foregroundStyle(p.slate.color)
            }
            HStack(spacing: 6) {
                ForEach(days, id: \.self["date"].str) { d in chip(d) }
            }
        }
    }

    private func chip(_ d: JSON) -> some View {
        let day = d["date"].str
        let rating = d["rating"].str
        let wd = Fmt.weekdayName(day)
        let today = day == model.today
        let canRest = ["safe", "tight", "late"].contains(rating)
        let tint: Color = rating == "safe" ? p.sage.color : rating == "busy" || rating == "played" || rating == "tried" ? p.faint.color : p.amber.color
        return Button { if canRest { asking = day } } label: {
            VStack(spacing: 4) {
                Text(wd.prefix(3)).font(.body(11, .medium)).foregroundStyle(p.slate.color)
                Text("\(Int(day.suffix(2)) ?? 0)").font(.body(16, .semibold)).monospacedDigit()
                    .foregroundStyle(today ? p.goldHi.color : p.ivory.color)
                Image(systemName: symbol(rating)).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
            }
            .frame(maxWidth: .infinity).frame(height: 66)
            .background(rating == "late" ? p.amber.color(0.12) : p.lacquer.color(0.6), in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(rating == "safe" ? p.sage.color(0.35) : rating == "tight" || rating == "late" ? p.amber.color(0.45) : p.lineSoft, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.95))
        .help(detail(d))
        .accessibilityLabel("\(wd), \(Fmt.shortDate(day)): \(detail(d))")
        .popover(isPresented: Binding(get: { asking == day }, set: { if !$0 { asking = nil } })) {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(wd), \(Fmt.shortDate(day))").font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                Text(detail(d)).font(.body(13)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button(model.t("deadlines.whatif.rest_here", ["day": wd])) { Task { await rest(day) } }
                        .arenaButton(rating == "safe" ? .gold : .plain, .sm).writes(model)
                    Button(model.t("common.cancel")) { asking = nil }.arenaButton(.ghost, .sm)
                }
            }
            .padding(16).frame(width: 300)
            .environment(\.palette, model.palette)
        }
    }

    private func symbol(_ rating: String) -> String {
        switch rating {
        case "safe": return "leaf"
        case "tight": return "exclamationmark.circle"
        case "late": return "xmark.circle"
        case "busy": return "calendar.badge.minus"
        default: return "minus"
        }
    }

    private func detail(_ d: JSON) -> String {
        switch d["rating"].str {
        case "safe": return model.t("deadlines.whatif.safe")
        case "tight": return model.t("deadlines.whatif.tight", ["title": d["worst"]["title"].str])
        case "late": return model.t("deadlines.whatif.late", ["title": d["worst"]["title"].str, "n": d["worst"]["short_matches"].i])
        case "busy": return model.t("deadlines.whatif.busy", ["reason": model.busyReason(d["reason"].str)])
        case "played": return model.t("deadlines.whatif.played")
        default: return ""
        }
    }

    private func rest(_ day: String) async {
        asking = nil
        if let r = await model.post("/api/rest-day/set", ["date": .string(day)]) {
            model.toast(model.t("schedule.rest_pick.done_set", ["day": Fmt.weekdayName(day)]), undo: r["action"]["id"].string)
        }
    }
}

/// When the deadline gets done at today's room: on track, tight or late.
struct ForecastLine: View {
    var f: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let status = f["status"].str
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: status == "ok" ? "checkmark.circle" : status == "tight" ? "exclamationmark.circle" : "xmark.circle")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(status == "ok" ? p.sage.color : p.amber.color).padding(.top, 2)
            Text(text(status)).font(.body(13)).foregroundStyle(status == "ok" ? p.slate.color : p.amberInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .help(model.t("deadlines.forecast.note"))
    }

    private func text(_ status: String) -> String {
        switch status {
        case "ok":
            let start = f["latest_start"].str
            if start.isEmpty || start <= model.today { return model.t("deadlines.forecast.ok_today") }
            return model.t("deadlines.forecast.ok", ["date": day(start)])
        case "tight": return model.t("deadlines.forecast.tight", ["date": day(f["finish"].str)])
        default: return model.t("deadlines.forecast.late", ["n": f["short_matches"].i, "due": day(f["due"].str)])
        }
    }

    private func day(_ iso: String) -> String { "\(Fmt.weekdayName(iso).prefix(3)) \(Fmt.shortDate(iso))" }
}

/// The due date, as a button: a popover with a calendar that previews the forecast with the new
/// date before it is saved (the what-if check for a due date).
struct DueDateButton: View {
    var d: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var open = false
    @State private var date = Date()
    @State private var preview: JSON = .null

    var body: some View {
        Button {
            date = Fmt.day(d["due_date"].str).map(dateOf) ?? Date()
            preview = .null
            open = true
        } label: {
            HStack(spacing: 4) {
                Text(model.t("common.due", ["date": "\(Fmt.weekdayName(d["due_date"].str).prefix(3)), \(Fmt.longDate(d["due_date"].str))"]))
                Image(systemName: "pencil").font(.system(size: 9, weight: .semibold)).foregroundStyle(p.faint.color)
            }
        }
        .buttonStyle(.plain)
        .help(model.t("deadlines.edit_due"))
        .writes(model)
        .popover(isPresented: $open) {
            VStack(alignment: .leading, spacing: 10) {
                Text(model.t("deadlines.edit_due")).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                DatePicker("", selection: $date, in: (Fmt.day(model.today).map(dateOf) ?? Date())..., displayedComponents: .date)
                    .datePickerStyle(.graphical).labelsHidden()
                if preview["deadlines"].on, let f = preview["deadlines"].list.first(where: { $0["id"].str == d["id"].str }) {
                    let st = f["status"].str
                    Text(st == "ok" ? model.t("deadlines.due_preview.ok") : st == "tight" ? model.t("deadlines.due_preview.tight")
                         : model.t("deadlines.due_preview.late", ["n": f["short_matches"].i]))
                        .font(.body(13)).foregroundStyle(st == "ok" ? p.sage.color : p.amberInk)
                }
                HStack(spacing: 8) {
                    Button(model.t("common.save")) { Task { await save() } }.arenaButton(.gold, .sm).keyboardShortcut(.defaultAction).writes(model)
                    Button(model.t("common.cancel")) { open = false }.arenaButton(.ghost, .sm).keyboardShortcut(.cancelAction)
                }
            }
            .padding(16).frame(width: 300)
            .environment(\.palette, model.palette)
            .task(id: date) { await check() }
        }
    }

    private var iso: String { isoDay(date) }

    private func check() async {
        preview = (try? await model.engine?.deadlinePlan(due: [d["id"].str: iso])) ?? .null
    }

    private func save() async {
        open = false
        guard iso != d["due_date"].str else { return }
        if let r = await model.post("/api/deadlines/update", ["id": d["id"], "due_date": .string(iso)]) {
            model.toast(model.t("deadlines.updated"), undo: r["action"]["id"].string)
        }
    }
}

/// A line of text that turns into a field when clicked; Return saves, Esc cancels.
struct InlineEdit: View {
    var value: String
    var placeholder: String
    var font: Font
    var color: Color
    var save: (String) async -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var editing = false
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        if editing {
            HStack(spacing: 6) {
                TextField(placeholder, text: $text)
                    .textFieldStyle(.plain).font(font).foregroundStyle(p.ivory.color)
                    .focused($focused)
                    .onSubmit { Task { await commit() } }
                    .onExitCommand { editing = false; FieldExit.leave() }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.lineStrong, lineWidth: 1))
                Button { Task { await commit() } } label: { Image(systemName: "checkmark") }.arenaButton(.plain, .sm)
                Button { editing = false } label: { Image(systemName: "xmark") }.arenaButton(.ghost, .sm)
            }
            .onAppear { focused = true }
        } else {
            Button {
                text = value
                editing = true
            } label: {
                HStack(spacing: 6) {
                    Text(value.isEmpty ? placeholder : value).font(font).foregroundStyle(value.isEmpty ? p.faint.color : color)
                        .multilineTextAlignment(.leading)
                    Image(systemName: "pencil").font(.system(size: 10, weight: .semibold)).foregroundStyle(p.faint.color)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .writes(model)
        }
    }

    private func commit() async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        editing = false
        if t != value { await save(t) }
    }
}

/// The deadline's steps (quests made from it), and the box that splits it into steps.
struct StepsBox: View {
    var d: JSON
    @Binding var writing: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var text = ""

    var body: some View {
        let steps = d["step_quests"].list
        let done = steps.filter { $0["is_done"].on }.count
        VStack(alignment: .leading, spacing: 8) {
            if !steps.isEmpty {
                HStack(spacing: 8) {
                    Text(model.t("deadlines.steps.title")).font(.body(12.5, .semibold)).foregroundStyle(p.gold.color)
                    Text(model.t("deadlines.steps.progress", ["done": done, "total": steps.count])).font(.body(12.5)).foregroundStyle(p.faint.color)
                }
                ForEach(steps, id: \.self["id"].str) { s in
                    Button { Task { await toggle(s) } } label: {
                        HStack(spacing: 10) {
                            Image(systemName: s["is_done"].on ? "checkmark.circle.fill" : "circle").foregroundStyle(s["is_done"].on ? p.gold.color : p.slate.color)
                            Text(s["title"].str).font(.body(13.5)).foregroundStyle(s["is_done"].on ? p.faint.color : p.ivory.color)
                                .strikethrough(s["is_done"].on, color: p.faint.color)
                            Spacer(minLength: 8)
                            if s["due_date"].on {
                                Text(Fmt.shortDate(s["due_date"].str)).font(.body(12)).monospacedDigit().foregroundStyle(p.faint.color)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .writes(model)
                }
            }
            if writing {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.t("deadlines.steps.hint")).font(.body(12.5)).foregroundStyle(p.slate.color)
                    TextEditor(text: $text)
                        .font(.body(13.5)).scrollContentBackground(.hidden)
                        .frame(height: 96).padding(6)
                        .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.lineStrong, lineWidth: 1))
                    HStack(spacing: 8) {
                        Button(model.t("deadlines.steps.create")) { Task { await make() } }.arenaButton(.gold, .sm).writes(model)
                        Button(model.t("common.cancel")) { writing = false; text = "" }.arenaButton(.ghost, .sm)
                    }
                }
            }
        }
    }

    private func make() async {
        let lines = text.split(whereSeparator: \.isNewline).map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !lines.isEmpty else { return }
        if let r = await model.post("/api/deadlines/steps", ["id": d["id"], "steps": JSON(strings: lines)]) {
            writing = false
            text = ""
            model.toast(model.t("deadlines.steps.made", ["n": r["tasks"].list.count]), undo: r["action"]["id"].string)
        }
    }

    private func toggle(_ s: JSON) async {
        if s["is_done"].on { _ = await model.post("/api/tasks/reopen", ["id": s["id"]]) }
        else { await model.completeQuest(s["id"].str) }
    }
}

/// The due-date popover's content as a plain view, for snapshots (a popover never draws there).
struct DueDateEditorSnapshot: View {
    var d: JSON
    var plan: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let f = plan["deadlines"].list.first { $0["id"].str == d["id"].str }
        VStack(alignment: .leading, spacing: 10) {
            Text(model.t("deadlines.edit_due")).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
            // (The calendar is a system control that snapshots cannot draw; the date stands in.)
            Text(Fmt.longDate(d["due_date"].str)).font(.body(13)).foregroundStyle(p.slate.color)
            if let f {
                let st = f["status"].str
                Text(st == "ok" ? model.t("deadlines.due_preview.ok") : st == "tight" ? model.t("deadlines.due_preview.tight")
                     : model.t("deadlines.due_preview.late", ["n": f["short_matches"].i]))
                    .font(.body(13)).foregroundStyle(st == "ok" ? p.sage.color : p.amberInk)
            }
            HStack(spacing: 8) {
                Button(model.t("common.save")) {}.arenaButton(.gold, .sm)
                Button(model.t("common.cancel")) {}.arenaButton(.ghost, .sm)
            }
        }
        .padding(16).frame(width: 300)
        .background(p.modalBg.color, in: RoundedRectangle(cornerRadius: 8))
    }
}
