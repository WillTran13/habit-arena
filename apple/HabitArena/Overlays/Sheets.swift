// The overlays as native sheets (plan section 7): the outcome (Start match is the Match
// found moment, MatchFound.swift), every form, confirm, the full log, and the codex proposal. Same fields, same
// words, same commands as the web app's overlays.js and actions.js.

import ArenaCore
import SwiftUI

let CHAMPION_COLORS: [(String, String)] = [
    ("#3987E5", "Lapis"), ("#D95926", "Copper"), ("#199E70", "Jade"), ("#C98500", "Saffron"),
    ("#D55181", "Rose"), ("#0CA30C", "Fern"), ("#9085E9", "Violet"), ("#E66767", "Coral"),
]
let CHAMPION_ICONS = ["brain", "briefcase", "book", "code", "pen", "music", "globe", "flask", "dumbbell", "chart", "camera", "compass", "cpu", "palette", "language", "mountain"]

/// The web app's champion icon names, as SF Symbols.
func championSymbol(_ name: String) -> String {
    [
        "brain": "brain.head.profile", "briefcase": "briefcase", "book": "book", "code": "chevron.left.forwardslash.chevron.right",
        "pen": "pencil.line", "music": "music.note", "globe": "globe", "flask": "flask", "dumbbell": "dumbbell",
        "chart": "chart.line.uptrend.xyaxis", "camera": "camera", "compass": "safari", "cpu": "cpu", "palette": "paintpalette",
        "language": "character.bubble", "mountain": "mountain.2", "shield": "shield", "leaf": "leaf", "run": "figure.run",
        "heart": "heart", "star": "star",
    ][name] ?? "shield"
}

struct SheetHost: View {
    var sheet: Sheet
    var body: some View {
        switch sheet {
        case let .outcome(fromTimer): OutcomeSheet(fromTimer: fromTimer)
        case let .quest(id, c): QuestForm(id: id, champion: c)
        case let .champion(id): ChampionForm(id: id)
        case let .deadline(id): DeadlineForm(id: id)
        case let .node(c, b): NodeForm(champion: c, branch: b)
        case let .busy(d): BusyForm(date: d)
        case let .wish(id): WishForm(id: id)
        case .checkup: CheckupSheet()
        case .log: LogSheet()
        case let .confirm(title, body, confirm, token): ConfirmSheet(title: title, message: body, confirm: confirm, token: token)
        case let .propose(chapter): ProposeSheet(chapter: chapter)
        case let .claim(wish): ClaimSheet(wish: wish)
        case let .chapter(key, n): ChapterSheet(key: key, n: n)
        case let .legend(id): LegendSheet(id: id)
        case .pauseCheck: PauseCheckSheet()
        }
    }
}

/// The frame every sheet shares: a Cinzel title, a close button, the body, the buttons.
struct SheetFrame<Content: View, Foot: View>: View {
    var title: String
    var sub: String? = nil
    var width: CGFloat = 520
    @ViewBuilder var content: Content
    @ViewBuilder var foot: Foot
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.display(21)).foregroundStyle(p.ivory.color).fixedSize(horizontal: false, vertical: true)
                    if let sub, !sub.isEmpty { Text(sub).font(.body(13.5)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer()
                IconButton(symbol: "xmark", label: model.t("common.close")) { model.sheet = nil }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.bottom, 18)
            content
            HStack(spacing: 10) { foot }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 22)
        }
        .padding(26)
        .frame(width: width)
        .background(p.modalBg.color)
    }
}

// MARK: - Start (energy check)

extension AppModel {
    /// energyMinutes() in overlays.js: the same rule as match_minutes in core/scoring.py.
    func energyMinutes(_ base: Int, _ energy: String) -> Int {
        let m = rules["match"]
        let factor = m["energy_length"][energy].double ?? 1
        if factor == 1 { return base }
        let longer = Int((Double(base) * factor / 5).rounded()) * 5
        return max(base, min(longer, m["long_match_max_minutes"].int ?? longer))
    }
}

/// A choice card (.choice): a title with its key, a value and a description.
struct ChoiceCard: View {
    var title: String
    var key: String
    var len: String? = nil
    var desc: String
    var on: Bool
    var action: () -> Void
    @Environment(\.palette) private var p
    @State var hover = false
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack { Text(title).font(.body(14.5, .semibold)).foregroundStyle(on ? p.goldHi.color : p.ivory.color); Spacer(); Kbd(key: key) }
                if let len { Text(len).font(.body(20, .semibold)).monospacedDigit().foregroundStyle(p.ivory.color) }
                Text(desc).font(.body(12.5)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)   // a row of cards keeps one height
            .background(on ? p.gold.color(0.1) : hover ? p.ivory.color(0.03) : p.well.color, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(on ? p.gold.color : hover ? p.lineStrong : p.line, lineWidth: on ? 1.5 : 1))
            .shadow(color: on ? p.gold.color(0.25) : .clear, radius: 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.975))
        .onHover { hover = $0 }
    }
}

// MARK: - Outcome

struct OutcomeSheet: View {
    var fromTimer: Bool
    @State var outcome = "progress"
    @State var note = ""
    @State var blocker = ""
    @State var complete = false
    @State var stretchHit = false
    @State var busy = false
    @State var typingNote = false
    @State var typingBlocker = false
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let m = model.state["active_match"]
        let typing = typingNote || typingBlocker
        // Rank revamp: each card shows this match's LP (its minutes x the result, x1.25 with a
        // stretch goal), cut to the LP time left today. Bonuses come on the result screen.
        let mins = min(m["planned_minutes"].i, Int((model.matchNumbers()?.elapsed ?? 0) / 60))
        let focus = model.state["focus"]
        let left = max(0, Int((focus["daily_limit_hours"].n * 60).rounded()) - focus["today_minutes"].i)
        let counted = focus.on ? min(mins, left) : mins
        let rank = model.rules.at("rank")
        VStack(alignment: .leading, spacing: 0) {
            Text(fromTimer ? model.t("match.time_up") : model.t("outcome.title")).font(.display(21)).foregroundStyle(p.ivory.color).padding(.bottom, 18)
            HStack(alignment: .top, spacing: 10) {
                ForEach([("shipped", "1"), ("progress", "2"), ("stuck", "3")], id: \.0) { k, key in
                    ChoiceCard(title: model.t("outcomes.\(k)"), key: key, len: "\(RankMath.sessionLP(counted, k, m["stretch"].on, rank)) LP",
                               desc: model.t("outcomes.\(k)_desc"), on: outcome == k) {
                        outcome = k
                        if k != "shipped" { complete = false }
                    }
                    // a digit typed into the note is text, not a choice
                    .keyboardShortcut(typing ? nil : KeyboardShortcut(KeyEquivalent(Character(key)), modifiers: []))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 16) {
                if outcome == "stuck" {
                    FieldBox(label: model.t("outcome.stuck_prompt")) { ArenaField(placeholder: model.t("outcome.stuck_hint"), text: $blocker, onFocus: { typingBlocker = $0 }) }
                }
                FieldBox(label: model.t("outcome.note")) { ArenaField(placeholder: model.t("outcome.note_hint"), text: $note, onSubmit: { save() }, onFocus: { typingNote = $0 }) }
                if m["stretch"].on {
                    Toggle(isOn: $stretchHit) {
                        Text.join(Text(model.t("outcome.stretch_hit")), Text("  (\(m["stretch_goal"].str))").foregroundStyle(p.faint.color)).font(.body(14))
                    }
                    .toggleStyle(.checkbox)
                    .help(model.t("outcome.stretch_note", ["x": jsNumber(Double(rank["stretch_pct"].int ?? 125) / 100)]))
                }
                if m["task_id"].on {
                    Toggle(isOn: Binding(get: { complete }, set: { complete = $0; if $0 { outcome = "shipped" } })) {
                        Text.join(Text(model.t("outcome.complete_quest")), Text("  (\(model.t("outcome.complete_hint")))").foregroundStyle(p.faint.color)).font(.body(14))
                    }
                    .toggleStyle(.checkbox)
                }
            }
            .padding(.top, 18)
            HStack {
                Spacer()
                Button(model.t("outcome.save")) { save() }.arenaButton(.gold, .lg).keyboardShortcut(.defaultAction).disabled(busy)
            }
            .padding(.top, 22)
        }
        .padding(26).frame(width: 600).background(p.modalBg.color)
        .interactiveDismissDisabled(fromTimer)
    }

    private func save() {
        guard !busy else { return }
        busy = true
        let hit: Bool? = model.state["active_match"]["stretch"].on ? stretchHit : nil
        Task { await model.finishMatch(outcome: outcome, note: note, blocker: blocker, complete: complete, stretchHit: hit); busy = false }
    }
}

// MARK: - Forms

struct QuestForm: View {
    var id: String?
    var champion: String?
    @State var title = ""
    @State var champ = ""
    @State var due: Date? = nil
    @State var size = "small"
    @State var step = ""
    @State var main = false
    @State var loaded = false
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let q = id.flatMap { qid in model.state["open_tasks"].list.first { $0["id"].str == qid } }
        let champs = model.activeChampions + model.state["champions"].list.filter { $0["is_vitality"].on }
        SheetFrame(title: q != nil ? model.t("quests.edit_title") : model.t("quests.add_title")) {
            VStack(alignment: .leading, spacing: 16) {
                FieldBox(label: model.t("quests.title"), hint: model.t("quests.title_hint")) { ArenaField(placeholder: "", text: $title) { save(q) } }
                HStack(spacing: 16) {
                    FieldBox(label: model.t("quests.champion")) {
                        Picker("", selection: $champ) { ForEach(champs, id: \.self["id"].str) { c in Text(c["name"].str).tag(c["id"].str) } }
                            .labelsHidden()
                    }
                    FieldBox(label: model.t("quests.due")) { DateField(date: $due) }
                }
                FieldBox(label: model.t("quests.size")) {
                    Segmented(options: ["small", "medium", "large"].map { ($0, model.t("quests.\($0)")) }, selection: $size)
                }
                FieldBox(label: model.t("quests.first_step")) { ArenaField(placeholder: model.t("quests.first_step_hint"), text: $step) }
                if q == nil { Toggle(model.t("quests.main"), isOn: $main).toggleStyle(.checkbox).font(.body(14)) }
            }
        } foot: {
            if let q {
                Button { Task { if await model.post("/api/tasks/archive", ["id": q["id"]]) != nil { model.sheet = nil; model.toast(model.t("quests.archived")) } } } label: {
                    HStack { Image(systemName: "archivebox"); Text(model.t("quests.archive")) }
                }.arenaButton(.ghost)
                Spacer()
            }
            Button(model.t("common.cancel")) { model.sheet = nil }.arenaButton()
            Button(q != nil ? model.t("quests.save") : model.t("quests.add")) { save(q) }.arenaButton(.gold).keyboardShortcut(.defaultAction)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            title = q?["title"].str ?? ""
            champ = q?["champion_id"].str ?? champion ?? champs.first?["id"].str ?? ""
            due = q?["due_date"].on == true ? Fmt.day(q!["due_date"].str).map { dateOf($0) } : nil
            size = q?["size"].on == true ? q!["size"].str : "small"
            step = q?["physical_action"].str ?? ""
        }
    }

    private func save(_ q: JSON?) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { model.toast(model.t("errors.title_required"), error: true); return }
        var body: JSON = ["title": .string(t), "champion_id": .string(champ), "due_date": due.map { .string(isoDay($0)) } ?? .null,
                          "size": .string(size), "physical_action": .string(step)]
        Task {
            if let q {
                body["id"] = q["id"]
                if await model.post("/api/tasks/update", body) != nil { model.sheet = nil; model.toast(model.t("common.saved")) }
            } else {
                body["is_main_quest"] = .bool(main)
                if let r = await model.post("/api/tasks", body) { model.sheet = nil; model.toast(model.t("quests.added"), undo: r["action"]["id"].string) }
            }
        }
    }
}

/// A date for a form field, from the engine's ISO day (noon, so time zones never move it).
func dateOf(_ d: LocalDay) -> Date {
    var c = DateComponents(); c.year = d.year; c.month = d.month; c.day = d.day; c.hour = 12
    return Calendar.current.date(from: c) ?? Date()
}
func isoDay(_ date: Date) -> String {
    let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
}

/// An optional date: a button that says "None" until you pick one.
struct DateField: View {
    @Binding var date: Date?
    var minimum: Date? = nil
    @Environment(\.palette) private var p
    var body: some View {
        HStack(spacing: 6) {
            if let d = date {
                DatePicker("", selection: Binding(get: { d }, set: { date = $0 }), in: (minimum ?? .distantPast)..., displayedComponents: .date)
                    .labelsHidden().datePickerStyle(.field)
                IconButton(symbol: "xmark.circle", label: "Clear") { date = nil }
            } else {
                Button { date = minimum ?? Date() } label: { HStack { Image(systemName: "calendar"); Text("—") } }.arenaButton(.plain, .sm)
            }
        }
    }
}

struct ChampionForm: View {
    var id: String?
    @State var name = ""
    @State var role = "School"
    @State var banked = "life"
    @State var goal = 4
    @State var duration = 25
    @State var color = "#3987E5"
    @State var icon = "book"
    @State var mode = "ranked"
    @State var preset = "standard"
    @State var parallel = false
    /// The Target End Date (a horizon, core/horizon.py): none for an open Champion.
    @State var endDate: Date? = nil
    @State var loaded = false
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let c = id.flatMap { model.champion($0) }
        let isVit = c?["is_vitality"].on ?? false
        SheetFrame(title: c != nil ? model.t("champion_form.edit_title") : model.t("champion_form.create_title"), width: 600) {
            VStack(alignment: .leading, spacing: 16) {
                FieldBox(label: model.t("champion_form.name"), hint: model.t("champion_form.name_hint")) {
                    ArenaField(placeholder: "", text: $name).disabled(isVit)
                }
                if !isVit {
                    HStack(spacing: 16) {
                        FieldBox(label: model.t("champion_form.role")) {
                            Picker("", selection: $role) { ForEach(["School", "Work", "Health", "Personal"], id: \.self) { Text(model.t("champions.roles.\($0)")).tag($0) } }.labelsHidden()
                        }
                        FieldBox(label: model.t("champion_form.banked")) {
                            Picker("", selection: $banked) { ForEach(BANKED, id: \.self) { Text($0).tag($0) } }.labelsHidden()
                        }
                    }
                    HStack(spacing: 16) {
                        FieldBox(label: model.t("champion_form.goal"), hint: model.t("champion_form.goal_hint")) {
                            NumberStepper(value: $goal, range: 1...21) { Text("\(goal)").font(.body(15, .semibold)).monospacedDigit().frame(minWidth: 30, alignment: .leading) }
                        }
                        FieldBox(label: model.t("champion_form.duration"), hint: model.t("champion_form.duration_hint")) {
                            NumberStepper(value: $duration, range: 10...120, step: 5) { Text("\(duration) \(model.t("common.min"))").font(.body(15, .semibold)).monospacedDigit().frame(minWidth: 60, alignment: .leading) }
                        }
                    }
                    // Rank revamp: how much time this craft needs to climb.
                    FieldBox(label: model.t("champion_form.preset"), hint: model.t("champion_form.preset_hint")) {
                        VStack(alignment: .leading, spacing: 6) {
                            Segmented(options: ["light", "standard", "intense"].map { ($0, model.t("champion_form.presets.\($0)")) }, selection: $preset)
                            Text(presetLine(preset)).font(.body(12.5)).foregroundStyle(p.slate.color)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    // A horizon: with an end date the rank runs until then, on a ladder scaled to its days.
                    FieldBox(label: model.t("champion_form.end_date"), hint: model.t("champion_form.end_date_hint")) {
                        VStack(alignment: .leading, spacing: 6) {
                            DateField(date: $endDate, minimum: horizonStart(c))
                            if let endDate { Text(horizonLine(c, endDate)).font(.body(12.5)).foregroundStyle(p.slate.color) }
                        }
                    }
                    // Several books at once: one node In Progress per branch, outside the limit of 1.
                    Toggle(isOn: $parallel) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.t("champion_form.parallel")).font(.body(14)).foregroundStyle(p.ivory.color)
                            Text(model.t("champion_form.parallel_hint")).font(.body(12.5)).foregroundStyle(p.slate.color)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .toggleStyle(.checkbox)
                }
                FieldBox(label: model.t("champion_form.color")) {
                    HStack(spacing: 10) {
                        ForEach(CHAMPION_COLORS, id: \.0) { hex, label in
                            Button { color = hex } label: {
                                Circle().fill(Color(hex: hex)).frame(width: 26, height: 26)
                                    .overlay(Circle().strokeBorder(.white.opacity(color.uppercased() == hex ? 0.9 : 0), lineWidth: 2).padding(-4))
                                    .shadow(color: color.uppercased() == hex ? Color(hex: hex, 0.7) : .clear, radius: 6)
                            }.buttonStyle(PressStyle(depth: 0.9)).help(label)
                        }
                    }
                }
                FieldBox(label: model.t("champion_form.icon")) {
                    // Eight across the full width (.icon-grid).
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                        ForEach(CHAMPION_ICONS, id: \.self) { n in
                            Button { icon = n } label: {
                                Image(systemName: championSymbol(n)).font(.system(size: 15))
                                    .frame(maxWidth: .infinity).frame(height: 38)
                                    .contentShape(Rectangle())
                                    .foregroundStyle(icon == n ? Color(hex: color) : p.slate.color)
                                    .background(icon == n ? Color(hex: color, 0.12) : p.well.color, in: RoundedRectangle(cornerRadius: 3))
                                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(icon == n ? Color(hex: color) : p.line, lineWidth: 1))
                            }.buttonStyle(PressStyle(depth: 0.9)).help(n)
                        }
                    }
                }
                if c != nil && !isVit {
                    FieldBox(label: model.t("champion_form.mode"), hint: model.t("champion_form.mode_hint")) {
                        Segmented(options: [("ranked", model.t("champion_form.ranked")), ("normal", model.t("champion_form.normal"))], selection: $mode)
                    }
                }
            }
        } foot: {
            if let c, !isVit {
                Button(c["is_benched"].on ? model.t("champions.activate") : model.t("champions.move_bench")) {
                    Task {
                        let body: JSON = c["is_benched"].on ? ["id": c["id"], "is_benched": false, "is_retired": false] : ["id": c["id"], "is_benched": true]
                        if await model.post("/api/champions/update", body) != nil {
                            model.sheet = nil
                            model.toast(model.t(c["is_benched"].on ? "champions.activated" : "champions.benched", ["name": c["name"].str]))
                        }
                    }
                }.arenaButton(.ghost)
                Button(model.t("champions.retire")) {
                    model.confirm(title: model.t("champions.retire"), body: model.t("champions.retire_confirm", ["name": c["name"].str]), confirm: model.t("champions.retire")) {
                        if await model.post("/api/champions/update", ["id": c["id"], "is_retired": true]) != nil {
                            if model.profileID == c["id"].str { model.show(.champions) }
                            model.toast(model.t("champions.retired", ["name": c["name"].str]))
                        }
                    }
                }.arenaButton(.ghost)
                Spacer()
            }
            Button(model.t("common.cancel")) { model.sheet = nil }.arenaButton()
            Button(c != nil ? model.t("champion_form.save") : model.t("champion_form.create")) { save(c) }.arenaButton(.gold).keyboardShortcut(.defaultAction)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let count = model.state["champions"].list.count
            name = c?["name"].str ?? ""
            role = c?["role"].string ?? "School"
            banked = c?["banked_section"].string ?? "life"
            goal = c?["weekly_goal"].int ?? 4
            duration = c?["default_duration"].int ?? (model.rules.at("match.default_duration_minutes").int ?? 25)
            color = c?["color"].string ?? CHAMPION_COLORS[max(0, count - 1) % CHAMPION_COLORS.count].0
            icon = c?["icon"].string ?? "book"
            mode = c?["mode"].string ?? "ranked"
            preset = c?["rank_preset"].string ?? (model.rules.at("rank.default_preset").string ?? "standard")
            parallel = c?["parallel_branches"].on ?? false
            endDate = c?["end_date"].string.flatMap { LocalDay(iso: $0) }.map(dateOf)
        }
    }

    /// The horizon's first day: today for a new Champion, its start for one that has a horizon
    /// (an older Champion without one: the engine checks the date).
    private func horizonStart(_ c: JSON?) -> Date? {
        if c == nil { return Date() }
        return c?["horizon"]["start"].string.flatMap { LocalDay(iso: $0) }.map(dateOf)
    }

    /// "30 days, Nov 23 to Dec 22": the horizon the chosen date makes.
    private func horizonLine(_ c: JSON?, _ end: Date) -> String {
        let start = c?["horizon"]["start"].string.flatMap { LocalDay(iso: $0) } ?? LocalDay(iso: model.today) ?? LocalDay(days: 0)
        let last = LocalDay(iso: isoDay(end)) ?? start
        return model.t("champion_form.end_date_days", ["days": max(1, last.days - start.days + 1), "start": Fmt.shortDate(start.iso), "end": Fmt.shortDate(last.iso)])
    }

    /// The preset's hours a week, kept up all season, to end it in Gold, Diamond and Challenger.
    private func presetLine(_ k: String) -> String {
        let hours = model.rules.at("rank.presets.\(k).hours_per_week").list
        let names = model.rules.at("tiers").list.map { $0["name"].str }
        func h(_ tier: String) -> String {
            guard let i = names.firstIndex(of: tier), i < hours.count else { return "?" }
            return jsNumber(hours[i].n)
        }
        return model.t("champion_form.preset_line", ["gold": h("Gold"), "diamond": h("Diamond"), "challenger": h("Challenger")])
            + " " + model.t("champion_form.preset_desc.\(k)")
    }

    private func save(_ c: JSON?) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { model.toast(model.t("errors.name_required"), error: true); return }
        var body: JSON = ["name": .string(n), "color": .string(color), "icon": .string(icon)]
        if !(c?["is_vitality"].on ?? false) {
            body["role"] = .string(role); body["banked_section"] = .string(banked)
            body["weekly_goal"] = .int(goal); body["default_duration"] = .int(duration)
            body["rank_preset"] = .string(preset)
            body["parallel_branches"] = .bool(parallel)
            // A new Champion sends a date only when it has one; an edit sends '' to clear it.
            if let endDate { body["end_date"] = .string(isoDay(endDate)) } else if c != nil { body["end_date"] = "" }
        }
        Task {
            if let c {
                body["id"] = c["id"]
                if !c["is_vitality"].on { body["mode"] = .string(mode) }
                if await model.post("/api/champions/update", body) != nil { model.sheet = nil; model.toast(model.t("champion_form.saved")); await model.reloadPageData() }
            } else if let r = await model.post("/api/champions", body) {
                model.sheet = nil
                model.toast(r["auto_benched"].on ? model.t("champions.auto_benched", ["name": n]) : model.t("champion_form.created", ["name": n]))
            }
        }
    }
}

let BANKED = ["data", "school", "social", "life"]

struct DeadlineForm: View {
    var id: String?
    @State var title = ""
    @State var champ = ""
    @State var due: Date? = nil
    @State var size = "medium"
    @State var estimate = 8
    @State var next = ""
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        SheetFrame(title: model.t("deadlines.form_title")) {
            VStack(alignment: .leading, spacing: 16) {
                FieldBox(label: model.t("deadlines.name"), hint: model.t("deadlines.name_hint")) { ArenaField(placeholder: "", text: $title) }
                HStack(spacing: 16) {
                    FieldBox(label: model.t("deadlines.champion")) {
                        Picker("", selection: $champ) { ForEach(model.activeChampions, id: \.self["id"].str) { c in Text(c["name"].str).tag(c["id"].str) } }.labelsHidden()
                    }
                    FieldBox(label: model.t("deadlines.due")) { DateField(date: $due, minimum: Date()) }
                }
                FieldBox(label: model.t("deadlines.size")) {
                    VStack(alignment: .leading, spacing: 8) {
                        Segmented(options: ["small", "medium", "large", "custom"].map { ($0, $0 == "custom" ? model.t("deadlines.size_custom") : model.t("deadlines.size_\($0)")) }, selection: $size)
                        if size == "custom" {
                            NumberStepper(value: $estimate, range: 1...200) { Text(model.t("deadlines.estimate") + ": \(estimate)").font(.body(13.5)).monospacedDigit() }
                        }
                    }
                }
                FieldBox(label: model.t("deadlines.next_action")) { ArenaField(placeholder: model.t("deadlines.next_hint"), text: $next) }
            }
        } foot: {
            Button(model.t("common.cancel")) { model.sheet = nil }.arenaButton()
            Button(model.t("deadlines.save")) { save() }.arenaButton(.gold).keyboardShortcut(.defaultAction)
        }
        .onAppear { if champ.isEmpty { champ = model.activeChampions.first?["id"].str ?? "" } }
    }
    private func save() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let due else { model.toast(model.t("errors.fields_required"), error: true); return }
        let est = size == "custom" ? estimate : (model.rules.at("deadlines.sizes.\(size)").int ?? 6)
        Task {
            if let r = await model.post("/api/deadlines", ["title": .string(t), "champion_id": .string(champ), "due_date": .string(isoDay(due)),
                                                           "size": .string(size), "estimate_matches": .int(est), "next_action": .string(next)]) {
                model.sheet = nil
                model.toast(model.t("deadlines.added"), undo: r["action"]["id"].string)
            }
        }
    }
}

struct NodeForm: View {
    var champion: String
    var branch: String
    @State var branchName = ""
    @State var title = ""
    @State var size = "medium"
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    var body: some View {
        let c = model.champion(champion)
        let branches = c?["branches"].objectValue.keys ?? []
        SheetFrame(title: model.t("tree.add_node"), sub: c?["name"].str) {
            VStack(alignment: .leading, spacing: 16) {
                FieldBox(label: model.t("tree.branch"), hint: model.t("tree.branch_hint")) {
                    HStack {
                        ArenaField(placeholder: model.t("tree.branch_hint"), text: $branchName)
                        if !branches.isEmpty {
                            if snap { Image(systemName: "chevron.down").foregroundStyle(p.slate.color).frame(width: 30) }
                            else {
                                Menu { ForEach(branches, id: \.self) { b in Button(b) { branchName = b } } } label: { Image(systemName: "chevron.down") }
                                    .menuStyle(.borderlessButton).frame(width: 30)
                            }
                        }
                    }
                }
                FieldBox(label: model.t("tree.node_title"), hint: model.t("tree.node_hint")) { ArenaField(placeholder: "", text: $title) { save() } }
                // Rank revamp: a bigger node gives a bigger bonus when it is done.
                FieldBox(label: model.t("tree.size"), hint: model.t("tree.size_hint")) {
                    VStack(alignment: .leading, spacing: 6) {
                        Segmented(options: ["small", "medium", "large"].map { ($0, model.t("tree.sizes.\($0)")) }, selection: $size)
                        Text(model.t("tree.size_lp", ["size": model.t("tree.sizes.\(size)"), "lp": model.rules.at("rank.node_bonus_lp.\(size)").int ?? 0]))
                            .font(.body(12.5)).foregroundStyle(p.slate.color)
                    }
                }
            }
        } foot: {
            Button(model.t("common.cancel")) { model.sheet = nil }.arenaButton()
            Button(model.t("tree.add_node")) { save() }.arenaButton(.gold).keyboardShortcut(.defaultAction)
        }
        .onAppear { branchName = branch.isEmpty ? (branches.first ?? "") : branch }
    }
    private func save() {
        Task {
            if let r = await model.post("/api/nodes/create", ["champion_id": .string(champion), "branch_name": .string(branchName), "title": .string(title),
                                                               "size": .string(size)]) {
                model.sheet = nil
                model.toast(model.t("common.saved"), undo: r["action"]["id"].string)
                await model.reloadPageData()
            }
        }
    }
}

struct BusyForm: View {
    var date: String
    @Environment(AppModel.self) private var model
    var body: some View {
        let reasons = model.words.value("deadlines.busy_reasons").objectValue
        SheetFrame(title: "\(model.t("deadlines.busy_title")): \(Fmt.shortDate(date))") {
            VStack(alignment: .leading, spacing: 16) {
                Text(model.t("deadlines.busy_hint")).font(.body(14)).foregroundStyle(Palette.base.slate.color)
                FlowRow(spacing: 8) {
                    ForEach(reasons.keys, id: \.self) { k in
                        Button(reasons[k]?.str ?? k) {
                            Task {
                                if let r = await model.post("/api/busy-days/toggle", ["date": .string(date), "reason": .string(k)]) {
                                    model.sheet = nil
                                    model.toast(model.t("deadlines.busy_marked"), undo: r["action"]["id"].string)
                                }
                            }
                        }.arenaButton(.plain, .sm)
                    }
                }
            }
        } foot: { EmptyView() }
    }
}

struct WishForm: View {
    var id: String?
    @State var name = ""
    @State var price = ""
    @State var note = ""
    @Environment(AppModel.self) private var model
    var body: some View {
        let w = id.flatMap { wid in model.pageData["shop"]?["wishes"].list.first { $0["id"].str == wid } }
        SheetFrame(title: w != nil ? model.t("rewards.edit_title") : model.t("rewards.add_title")) {
            VStack(alignment: .leading, spacing: 16) {
                FieldBox(label: model.t("rewards.name")) { ArenaField(placeholder: model.t("rewards.name_ph"), text: $name) }
                FieldBox(label: model.t("rewards.price")) { ArenaField(placeholder: "50", text: $price) }
                FieldBox(label: model.t("rewards.note")) { ArenaField(placeholder: model.t("rewards.note_ph"), text: $note) }
            }
        } foot: {
            Button(model.t("common.cancel")) { model.sheet = nil }.arenaButton()
            Button(model.t("rewards.save")) { save(w) }.arenaButton(.gold).keyboardShortcut(.defaultAction)
        }
        .onAppear { if let w { name = w["name"].str; price = w["price"].str; note = w["note"].str } }
    }
    private func save(_ w: JSON?) {
        let body: JSON = ["name": .string(name), "price": .int(Int(price.trimmingCharacters(in: .whitespaces)) ?? 0), "note": .string(note)]
        Task {
            var b = body
            if let w { b["id"] = w["id"] }
            if let r = await model.post(w != nil ? "/api/shop/wish/update" : "/api/shop/wish", b) {
                model.sheet = nil
                model.pageData["shop"] = r["shop"]
                if w == nil { model.toast(model.t("rewards.added_toast", ["name": r["wish"]["name"].str]), undo: r["action"]["id"].string) }
            }
        }
    }
}

struct ConfirmSheet: View {
    var title: String
    var message: String
    var confirm: String
    var token: Int
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        SheetFrame(title: title, width: 440) {
            Text(message).font(.body(14)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true)
        } foot: {
            Button(model.t("common.cancel")) { model.sheet = nil }.arenaButton()
            Button(confirm) { Task { await model.runConfirm(token) } }.arenaButton(.gold).keyboardShortcut(.defaultAction)
        }
    }
}

/// After a long pause: resume, finish with the time played so far, or cancel (a match under the
/// win line can still be canceled; a longer one already counts).
struct PauseCheckSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let played = Int(((model.matchNumbers()?.elapsed ?? 0) / 60).rounded(.down))
        let counts = (model.matchNumbers()?.elapsed ?? 0) >= model.minWinSeconds
        SheetFrame(title: model.t("match.pause_check_title"), width: 460) {
            Text(model.t("match.pause_check_body", ["time": Fmt.clock(model.pauseSeconds()), "min": played]))
                .font(.body(14)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true)
        } foot: {
            if counts {
                Button(model.t("match.pause_check_finish", ["min": played])) { model.sheet = .outcome(fromTimer: false) }
                    .arenaButton().writes(model)
            } else {
                Button(model.t("match.pause_check_cancel")) {
                    Task {
                        if await model.post("/api/matches/cancel") != nil {
                            model.sheet = nil; model.arenaOpen = false; Notifier.matchEnded(); model.toast(model.t("match.ended"))
                        }
                    }
                }
                .arenaButton().writes(model)
            }
            Button(model.t("match.pause_check_resume")) { Task { model.sheet = nil; await model.resumeMatch() } }
                .arenaButton(.gold).keyboardShortcut(.defaultAction).writes(model)
        }
    }
}

struct LogSheet: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        SheetFrame(title: model.t("log.title"), sub: model.t("log.hint")) {
            MaybeScroll { ActionLog(limit: 50) }.frame(maxHeight: 460)
        } foot: { Button(model.t("common.close")) { model.sheet = nil }.arenaButton() }
    }
}

struct ProposeSheet: View {
    var chapter: String
    @State var what = ""
    @State var why = ""
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap

    /// A few lines of text (a still look-alike in snapshots: the editor is AppKit's).
    @ViewBuilder private func editor(_ text: Binding<String>, height: CGFloat) -> some View {
        if snap { SnapField(text: text.wrappedValue, height: height) }
        else {
            TextEditor(text: text).font(.body(14)).frame(height: height).scrollContentBackground(.hidden).padding(6)
                .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
        }
    }

    var body: some View {
        SheetFrame(title: model.t("codex.propose_title"), sub: chapter) {
            VStack(alignment: .leading, spacing: 16) {
                FieldBox(label: model.t("codex.what")) { editor($what, height: 70) }
                FieldBox(label: model.t("codex.why")) { editor($why, height: 90) }
            }
        } foot: {
            Button(model.t("common.cancel")) { model.sheet = nil }.arenaButton()
            Button(model.t("codex.send")) {
                Task {
                    if await model.post("/api/codex/propose", ["what": .string(what), "why": .string(why), "chapter_title": .string(chapter)]) != nil {
                        model.sheet = nil
                        model.toast(model.t("codex.proposed"))
                        await model.reloadPageData()
                    }
                }
            }.arenaButton(.gold).keyboardShortcut(.defaultAction)
        }
    }
}
