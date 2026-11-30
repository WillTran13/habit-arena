// The big moments (overlays.js): Victory with the LP counting up and the marks filling,
// a promotion with the crest swapping, then the Recall break; and the Weekly Checkup.

import ArenaCore
import ArenaSound
import Charts
import SwiftUI

// MARK: - Victory

struct VictoryView: View {
    var victory: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var seasonPalette
    /// The result shows on a dark screen: a light season draws it in the tower's dark colors, as
    /// Match Found, the break card and the break screen do (its own were dark text on the dark:
    /// found on November 25, 2026, drawing a light theme).
    private var p: Palette { seasonPalette.isLight ? .base : seasonPalette }
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State var shown = 0
    @State var final = false
    @State var appearAt = Date()

    var body: some View {
        let v = victory
        ZStack {
            Color(hex: "#020610", 0.92).ignoresSafeArea()
            Rays(count: 36, alpha: 0.07).ignoresSafeArea()
            if v["is_win"].on { win(v) } else { notWin }
        }
        .contentShape(Rectangle())
        .onTapGesture { if !final && v["is_win"].on { finishCount() } }
        .onAppear { start() }
        .environment(\.palette, p)
        .environment(\.colorScheme, .dark)
    }

    private var notWin: some View {
        VStack(spacing: 14) {
            Text(model.t("victory.not_win")).font(.body(15)).foregroundStyle(p.slate.color).multilineTextAlignment(.center)
            Button(model.t("victory.continue")) { model.finishVictory() }.arenaButton().keyboardShortcut(.defaultAction)
            if let id = model.victoryActionID {
                Button { model.victory = nil; Task { await model.undo(id) } } label: { HStack { Image(systemName: "arrow.uturn.backward"); Text(model.t("undo.undo_match")) } }
                    .arenaButton(.ghost, .sm)
            }
        }
        .padding(40)
    }

    private func win(_ v: JSON) -> some View {
        let nr = v["new_rank"], pr = v["prev_rank"]
        let promo = v["is_promoted"].on
        let lines = victoryLines(v)
        let why = v["guard"].on ? model.words.value("victory.why_no_lp")[v["guard"].str].string : nil
        return VStack(spacing: 10) {
            Text(model.t("victory.title").uppercased()).font(.display(44, bold: true)).tracking(8)
                .foregroundStyle(LinearGradient(colors: [Color(hex: "#FFF8E1"), Color(hex: "#E9D5A4"), Color(hex: "#C8AA6E")], startPoint: .top, endPoint: .bottom))
                .shadow(color: Color(hex: "#C8AA6E", 0.5), radius: 20)
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: final)) { ctx in
                let k = final ? 1 : min(1, max(0, ctx.date.timeIntervalSince(appearAt) - 0.3) / 1.2)
                ZStack {
                    if promo && k < 0.55 {
                        Crest(tier: pr["crest_tier"].str, size: 170).opacity(1 - k / 0.55).scaleEffect(1 - 0.15 * k)
                    }
                    Crest(tier: nr["crest_tier"].str, size: 170)
                        .opacity(promo ? max(0, (k - 0.35) / 0.65) : 1)
                        .scaleEffect(promo ? 0.8 + 0.2 * min(1, k * 1.4) : (final ? 1 : 0.92 + 0.08 * k))
                    if promo {
                        Circle().strokeBorder(p.goldHi.color(0.8 * (1 - k)), lineWidth: 2).frame(width: 120 + 200 * k, height: 120 + 200 * k)
                    }
                }
                .frame(width: 220, height: 220)
            }
            if promo {
                Text(v["is_apex_promotion"].on ? model.t("victory.apex", ["tier": nr["tier"].str]) : v["is_tier_promotion"].on ? model.t("victory.tier", ["tier": nr["tier"].str]) : model.t("victory.promotion", ["rank": nr["display_name"].str]))
                    .font(.display(22, bold: true)).foregroundStyle(p.goldHi.color)
            } else {
                Text(nr["display_name"].str).font(.display(20)).foregroundStyle(p.ivory.color)
            }
            if nr["marks_total"].i > 0 { Marks(on: nr["marks"].i, total: nr["marks_total"].i, large: true) }
            Text.join(Text("+\(shown) ").font(.display(56, bold: true)), Text("LP").font(.display(24, bold: true)))
                .foregroundStyle(p.goldHi.color).monospacedDigit()
                .contentTransition(.numericText(value: Double(shown)))
            // Rank revamp: Embers follow reward points (today's fixed values), not rank LP.
            let embers = (v.has("reward_points") ? v["reward_points"].i : v["lp_earned"].i) * (model.rules.at("shop.embers_per_point").int ?? 1)
            if embers > 0 {
                HStack(spacing: 6) {
                    EmberGem(size: 18)
                    Text(model.t("rewards.victory_embers", ["n": embers]))
                }.font(.body(13.5)).foregroundStyle(p.slate.color)
            }
            if let why { Text(why).font(.body(13.5)).foregroundStyle(p.slate.color).multilineTextAlignment(.center).frame(maxWidth: 440) }
            if v["breakdown"]["over_limit_minutes"].i > 0 {
                Text(model.t("victory.over_limit", ["min": v["breakdown"]["over_limit_minutes"].i]))
                    .font(.body(13.5)).foregroundStyle(p.slate.color).multilineTextAlignment(.center).frame(maxWidth: 440)
            }
            if !lines.isEmpty {
                VStack(spacing: 4) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, l in
                        HStack { Text(l.0).foregroundStyle(p.slate.color); Spacer(); Text("+\(l.1)").fontWeight(.semibold).foregroundStyle(p.ivory.color) }
                            .font(.body(13.5)).monospacedDigit()
                            .opacity(final || reduce ? 1 : 0)
                            .animation(.easeOut(duration: 0.4).delay(final ? 0 : 0.9 + Double(i) * 0.18), value: final)
                    }
                }
                .frame(width: 300).padding(.top, 4)
            }
            let weekly = v["weekly_after"]
            if weekly.on, weekly["goal"].i > 0 {
                let streak = v["daily_streak_after"].i > v["daily_streak_before"].i ? " · \(model.t("victory.streak", ["n": v["daily_streak_after"].i]))" : ""
                Text((weekly["met"].on ? model.t("victory.weekly_met", ["wins": weekly["wins"].i, "goal": weekly["goal"].i]) : model.t("victory.weekly", ["wins": weekly["wins"].i, "goal": weekly["goal"].i])) + streak)
                    .font(.body(13.5)).foregroundStyle(p.slate.color)
            }
            if v["banked_exported"].on { Text(model.t("victory.banked")).font(.body(12.5)).foregroundStyle(p.faint.color) }
            Button { model.finishVictory() } label: { HStack(spacing: 8) { Text(model.t("victory.continue")); Kbd(key: "Enter", onGold: true) } }
                .arenaButton(.gold).keyboardShortcut(.defaultAction).padding(.top, 10)
            if let id = model.victoryActionID {
                Button { model.victory = nil; Task { await model.undo(id) } } label: { HStack { Image(systemName: "arrow.uturn.backward"); Text(model.t("undo.undo_match")) } }
                    .arenaButton(.ghost, .sm)
            }
        }
        .padding(40)
    }

    private func victoryLines(_ v: JSON) -> [(String, Int)] {
        var out: [(String, Int)] = []
        let b = v["breakdown"]
        if b.has("base") {
            let key = b["stretch"].on ? "victory.base_stretch" : "victory.base"
            out.append((model.t(key, ["outcome": model.t("outcomes.\(v["outcome"].str)")]), b["base"].i))
        }
        if b["first_win"].on { out.append((model.t("victory.first_win"), b["first_win"].i)) }
        if b["placement"].on { out.append((model.t("victory.placement"), b["placement"].i)) }
        for x in v["bonuses"].list {
            out.append((x["source"].str == "weekly_goal" ? model.t("victory.weekly_goal") : model.t("sources.\(x["source"].str)"), x["points"].i))
        }
        return out
    }

    private func start() {
        appearAt = Date()
        let target = victory["lp_earned"].i
        // Nothing to count (0 LP): no point pips; the result sound already said "no points".
        if reduce || !victory["is_win"].on || target <= 0 { shown = target; final = true; return }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            let steps = 30
            for i in 1...steps {
                if final { break }
                let x = Double(i) / Double(steps)
                withAnimation(.linear(duration: 0.03)) { shown = Int((Double(target) * (1 - pow(1 - x, 3))).rounded()) }
                if i % 3 == 0 { Sound.play(.points) }
                try? await Task.sleep(for: .milliseconds(30))
            }
            shown = target
            // Then a mark that filled, and a streak that grew (docs/SOUND.md).
            if victory["marks_gained"].i > 0 {
                try? await Task.sleep(for: .milliseconds(250))
                Sound.play(.mark(victory["marks_after"].i))
            }
            if victory["daily_streak_after"].i > victory["daily_streak_before"].i || victory["weekly_after"].i > victory["weekly_before"].i {
                try? await Task.sleep(for: .milliseconds(450))
                Sound.play(.streak)
            }
            try? await Task.sleep(for: .seconds(1.6))
            final = true
        }
    }
    private func finishCount() { shown = victory["lp_earned"].i; final = true }
}

// MARK: - Recall break

/// A break that was earned but not started: a small card over the window, with a living
/// preview of the calm scene. Start opens the full-screen break (BreakScene.swift); Later keeps
/// it in the menu bar as "Break ready"; Skip drops it. Return starts, Esc is Later.
struct RecallView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.snapshotting) private var snap
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The living scene behind the card plays for a minute, then rests on that moment: a card
    /// left waiting (you walked away after a win) no longer draws all day (ERROR_PATTERNS P18).
    @State private var restAt: Double? = nil
    /// Seconds before it rests (the self-test makes it short).
    static var restAfter: Double = 60

    /// A long break's line: the matches in a row that earned it (counted when its match ended, so
    /// it still reads right after Later; never under the rule's threshold), "1 match" for one.
    private func longBody(_ r: Recall) -> String {
        let n = r.inRow ?? max(model.state["matches_in_row"].i, model.rules.at("match.long_break_threshold_matches").int ?? 3)
        return n == 1 ? model.t("recall.long_body_one", ["min": r.minutes]) : model.t("recall.long_body", ["n": n, "min": r.minutes])
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea().onTapGesture { model.recallOpen = false }
            if let r = model.recall {
                let cp = model.rules.at("care_points.recall_break_finished").int ?? 2
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        PetalShape().fill(Color(red: 1, green: 0.78, blue: 0.86))
                            .frame(width: 15, height: 18).rotationEffect(.degrees(-24))
                        Text(model.breakTitle(r))
                            .font(.display(24)).foregroundStyle(Color(red: 0.99, green: 0.94, blue: 0.95))
                    }
                    Text(r.kind == "long" ? longBody(r) : model.t("recall.body", ["min": r.minutes, "cp": cp]))
                        .font(.body(14)).foregroundStyle(Color.white.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                    Spacer(minLength: 18)
                    HStack(spacing: 10) {
                        Button { model.startRecall() } label: {
                            HStack(spacing: 7) {
                                Text(r.kind == "long" ? model.t("recall.start_long", ["min": r.minutes]) : model.t("recall.start"))
                                Kbd(key: "\u{21A9}", onGold: true)
                            }
                        }
                        .arenaButton(.gold).keyboardShortcut(.defaultAction)
                        Button { model.recallOpen = false } label: { HStack(spacing: 7) { Text(model.t("recall.later")); Kbd(key: "esc") } }
                            .arenaButton(.ghost).keyboardShortcut(.cancelAction)
                        Spacer(minLength: 0)
                        Button(model.t("recall.skip")) { model.skipRecall() }.arenaButton(.ghost, .sm)
                    }
                }
                .padding(26)
                .frame(width: 520, height: 280, alignment: .topLeading)
                .background {
                    ZStack {
                        // The living petals (Will's choice). Their art, some 45 MB, goes when the card
                        // closes without a break starting (Later, Skip), not at the next break's end.
                        BreakScene(still: snap || reduce || restAt != nil, time: restAt)
                            .onDisappear { if model.recall?.started == nil { PaintBank.purge() } }
                            .task {
                                guard !(snap || reduce) else { return }
                                try? await Task.sleep(for: .seconds(RecallView.restAfter))
                                if !Task.isCancelled { restAt = SceneClock().time(Date()) }
                            }
                        // darker at the top and bottom, so the words and buttons stay easy to read
                        LinearGradient(stops: [.init(color: .black.opacity(0.5), location: 0), .init(color: .clear, location: 0.5),
                                               .init(color: .black.opacity(0.35), location: 1)], startPoint: .top, endPoint: .bottom)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color(red: 1, green: 0.8, blue: 0.88).opacity(0.18), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 30, y: 12)
                .environment(\.palette, model.palette.isLight ? .base : model.palette)
                .environment(\.colorScheme, .dark)
            }
        }
    }
}

// MARK: - Weekly Checkup (4 steps: look, reflect, plan, commit)

struct CheckupPreset {
    var recap: JSON
    var schedWeek: String
    var schedData: JSON
    var goals: [String: Int]
    var modes: [String: String]
    var capacity: Int
    var mainQuest: String
    var blocked: String
    var wellbeing: JSON = .null
}

struct CheckupSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    @State var step = 0
    @State var recap: JSON = .null
    @State var worked = ""
    @State var blocked = ""
    @State var change = ""
    @State var prevHelped = ""
    @State var goals: [String: Int] = [:]
    @State var modes: [String: String] = [:]
    @State var capacity = 10
    @State var mainQuest = ""
    /// A new quest typed in the plan step: made on Commit, and it becomes the Main Quest.
    @State var newMain = ""
    @State var newMainChampion = ""
    @State var hintDone: Set<Int> = []
    // Next week's shifts: a draft here, previewed by the engine, saved as one action.
    @State var schedWeek = ""
    @State var schedData: JSON = .null
    @State var schedDraft = JSONObject()
    @State var schedSaved: [String: JSON] = [:]
    /// The reviewed week's wellbeing check (WellbeingViews.swift).
    @State var wellbeing: JSON = .null
    /// The Well Keeper's readings (the Still Pool): the last one's storms help Reflect.
    @State var insider: JSON = .null
    private let steps = ["look", "reflect", "plan", "commit"]

    /// The sheet opens on Look. Snapshots open any step, with the data already loaded.
    init(step: Int = 0, preset: CheckupPreset? = nil) {
        _step = State(initialValue: step)
        if let p = preset {
            _recap = State(initialValue: p.recap)
            _schedWeek = State(initialValue: p.schedWeek)
            _schedData = State(initialValue: p.schedData)
            _goals = State(initialValue: p.goals)
            _modes = State(initialValue: p.modes)
            _capacity = State(initialValue: p.capacity)
            _mainQuest = State(initialValue: p.mainQuest)
            _blocked = State(initialValue: p.blocked)
            _wellbeing = State(initialValue: p.wellbeing)
        }
    }

    /// What the sheet loads when it opens (used directly by snapshots).
    static func preset(_ model: AppModel) async -> CheckupPreset? {
        guard let e = model.engine, let recap = try? await e.recap() else { return nil }
        var goals: [String: Int] = [:], modes: [String: String] = [:]
        for c in model.state["champions"].list where !c["is_vitality"].on {
            goals[c["id"].str] = c["weekly_goal"].i
            modes[c["id"].str] = c["is_benched"].on ? "bench" : c["mode"].str
        }
        let week = Fmt.addDays(recap["week_start"].str, 7)
        let cap = Int(model.state.at("settings.capacity").n)
        return CheckupPreset(recap: recap, schedWeek: week, schedData: (try? await e.schedule(week)) ?? .null, goals: goals, modes: modes,
                             capacity: cap > 0 ? cap : 10, mainQuest: model.state["main_quest"]["id"].str,
                             blocked: recap["has_blocker"].on ? recap["top_blocker"].str : "",
                             wellbeing: (try? await e.wellbeing(recap["week_start"].str)) ?? .null)
    }

    var body: some View {
        let champs = model.state["champions"].list.filter { !$0["is_vitality"].on }
        SheetFrame(title: model.t("checkup.title"), width: 760) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 6) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, st in
                        Button { Task { await saveShifts(); step = i } } label: {
                            HStack(spacing: 8) {
                                Group {
                                    if i < step { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) } else { Text("\(i + 1)").font(.body(12, .bold)) }
                                }
                                .frame(width: 20, height: 20)
                                .background(i <= step ? p.gold.color : p.well.color, in: Circle())
                                .foregroundStyle(i <= step ? p.goldInk.color : p.slate.color)
                                Text(model.t("checkup.steps.\(st)")).font(.body(13, .medium)).foregroundStyle(i == step ? p.goldHi.color : p.slate.color)
                            }
                            .padding(.horizontal, 10).frame(height: 32)
                            .background(i == step ? p.gold.color(0.08) : .clear, in: RoundedRectangle(cornerRadius: 3))
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityAddTraits(i == step ? .isSelected : [])
                    }
                }
                if !recap.on { ProgressView() }
                else {
                    MaybeScroll {
                        Group {
                            switch step {
                            case 0: look
                            case 1: reflect
                            case 2: plan(champs)
                            default: commit(champs)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    // A snapshot has no scroll view, so it shows the whole step.
                    .frame(maxHeight: snap ? nil : 560, alignment: .top)
                }
            }
            .frame(minHeight: 380, alignment: .top)
        } foot: {
            Button(step == 3 ? model.t("common.close") : model.t("checkup.skip_step")) { Task { await skip() } }.arenaButton(.ghost)
            Spacer()
            if step > 0 { Button(model.t("common.back")) { step -= 1 }.arenaButton() }
            if step == 3 {
                Button("\(model.t("checkup.commit")) · +\(model.rules.at("care_points.weekly_checkup").i) CP") { Task { await commitNow(champs) } }
                    .arenaButton(.gold).keyboardShortcut(.defaultAction).writes(model)
            } else {
                Button(model.t("common.next")) { Task { await saveShifts(); step += 1 } }.arenaButton(.gold).keyboardShortcut(.defaultAction)
            }
        }
        .task {
            if recap.on { return }   // opened with a preset
            recap = (try? await model.engine?.recap()) ?? .null
            capacity = Int(model.state.at("settings.capacity").n)
            if capacity <= 0 { capacity = 10 }
            mainQuest = model.state["main_quest"]["id"].str
            if recap["has_blocker"].on { blocked = recap["top_blocker"].str }
            for c in model.state["champions"].list where !c["is_vitality"].on {
                goals[c["id"].str] = c["weekly_goal"].i
                modes[c["id"].str] = c["is_benched"].on ? "bench" : c["mode"].str
            }
            // The plan is for the week after the reviewed week; its shifts come from the Schedule.
            schedWeek = Fmt.addDays(recap["week_start"].str, 7)
            schedData = (try? await model.engine?.schedule(schedWeek)) ?? .null
            wellbeing = (try? await model.engine?.wellbeing(recap["week_start"].str)) ?? .null
        }
    }

    // MARK: Look

    private var look: some View {
        let r = recap
        let tr = r["trends"]
        let cols = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
        return VStack(alignment: .leading, spacing: 16) {
            Text("\(model.t("checkup.look_title", ["date": Fmt.shortDate(r["week_start"].str)])) – \(Fmt.shortDate(r["week_end"].str))")
                .font(.body(14)).foregroundStyle(p.slate.color)
            LazyVGrid(columns: cols, alignment: .leading, spacing: 16) {
                metric(model.t("stats.focus_hours"), "\(r["focus_hours"].str) h", tr["focus_hours"].str)
                metric(model.t("stats.matches_won"), r["matches_won"].str, tr["matches_won"].str)
                metric(model.t("stats.ship_rate"), "\(Int(r["ship_rate"].n.rounded()))%", tr["ship_rate"].str, "\(r["shipped_count"].i) shipped")
                metric(model.t("checkup.goals_met"), "\(r["goals_met"].i) of \(r["goals_total"].i)", tr["goals"].str)
                metric(model.t("stats.balance"), "\(Int(r["balance_cp_percent"].n.rounded()))% care", tr["cp_percent"].str, r["is_balanced_week"].on ? model.t("board.balanced") : nil)
                metric(model.t("checkup.best_day"), r["best_day"].str, nil, "\(model.t("stats.prime_rate")): \(Int(r["prime_time_hit_rate"].n.rounded()))%")
            }
            BarsChart(data: r["four_week_bars"].list.enumerated().map { i, b in
                BarDatum(id: i, label: Fmt.shortDate(b["week_start"].str), value: b["hours"].n, highlight: b["is_target"].on,
                         tip: "\(model.t("stats.week_of", ["date": Fmt.shortDate(b["week_start"].str)])): \(b["hours"].str) h")
            }, height: 130)
            Notice(symbol: "info.circle", title: model.t("checkup.top_blocker"), bodyText: r["has_blocker"].on ? r["top_blocker"].str : model.t("checkup.no_blocker"))
            if wellbeing["week_start"].on { WellbeingPanel(w: wellbeing, checkup: true) }
        }
    }

    private func metric(_ label: String, _ value: String, _ trend: String?, _ sub: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.body(12.5, .medium)).foregroundStyle(p.slate.color)
            HStack(spacing: 8) {
                Text(value).font(.body(24, .semibold)).monospacedDigit().foregroundStyle(p.ivory.color)
                if let trend { TrendIcon(trend: trend) }
            }
            if let sub, !sub.isEmpty { Text(sub).font(.body(12.5)).foregroundStyle(p.faint.color) }
        }
    }

    // MARK: Reflect

    private var reflect: some View {
        VStack(alignment: .leading, spacing: 16) {
            let pc = model.state.at("checkup.prev_change")
            if pc.on {
                FieldBox(label: model.t("checkup.q_prev", ["change": pc["text"].str])) {
                    Segmented(options: ["yes", "partly", "no"].map { ($0, model.t("common.\($0)")) }, selection: $prevHelped)
                }
            }
            FieldBox(label: model.t("checkup.q_worked")) { ArenaField(placeholder: "", text: limited($worked)) }
            FieldBox(label: model.t("checkup.q_blocked")) { ArenaField(placeholder: "", text: limited($blocked)) }
            FieldBox(label: model.t("checkup.q_change")) { ArenaField(placeholder: "", text: limited($change)) }
            insiderHint
        }
        .task { if !insider.on { insider = (try? await model.engine?.insiderReadings()) ?? .null } }
    }

    /// The Insider's last reading, read only: what it saw get in the way (November 30, 2026).
    @ViewBuilder private var insiderHint: some View {
        // The storms of the last reading (a reading from before the Still Pool calls them threats).
        let last = insider.list.first
        let storms = StillPool.parts((last ?? .null)["reading"]).storms
        if let r = last, !storms.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(model.t("insider.checkup_title", ["date": Fmt.longDate(r["created_at"].str)])).font(.body(13, .semibold)).foregroundStyle(p.gold.color)
                ForEach(Array(storms.enumerated()), id: \.offset) { _, th in
                    Text(model.t("insider.checkup_threat", ["name": th["name"].str, "counter": th["action"].str]))
                        .font(.body(13)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
        } else {
            Text(model.t("insider.checkup_none")).font(.body(12.5)).foregroundStyle(p.faint.color)
        }
    }

    private func modeName(_ m: String) -> String {
        m == "bench" ? model.t("checkup.mode_bench") : m == "normal" ? model.t("champion_form.normal") : model.t("champion_form.ranked")
    }

    /// maxlength="200" in the web form.
    private func limited(_ b: Binding<String>) -> Binding<String> {
        Binding(get: { b.wrappedValue }, set: { b.wrappedValue = String($0.prefix(200)) })
    }

    // MARK: Plan

    private func plan(_ champs: [JSON]) -> some View {
        let planned = champs.reduce(0) { $0 + ((modes[$1["id"].str] ?? "ranked") == "ranked" ? (goals[$1["id"].str] ?? 0) : 0) }
        let pace = model.state["deadlines"].list.filter { !$0["is_done"].on }.reduce(0) { $0 + $1.at("pace.matches_this_week").i }
        let over = planned + pace > capacity
        return VStack(alignment: .leading, spacing: 12) {
            shifts
            Text(model.t("checkup.plan_goals")).font(.body(13, .semibold)).foregroundStyle(p.ivory.color).padding(.top, 8)
            ForEach(champs, id: \.self["id"].str) { c in
                let id = c["id"].str
                HStack(spacing: 14) {
                    HStack(spacing: 8) { Dot(color: Color(hex: c["color"].str)); Text(c["name"].str).font(.body(14)) }.frame(width: 220, alignment: .leading)
                    NumberStepper(value: Binding(get: { goals[id] ?? 1 }, set: { goals[id] = $0 }), range: 1...21) {
                        Text("\(goals[id] ?? 1)").font(.body(14, .semibold)).monospacedDigit().frame(width: 26)
                    }
                    .accessibilityLabel("\(model.t("champion_form.goal")) \(c["name"].str)")
                    if snap {
                        SnapField(text: modeName(modes[id] ?? "ranked"), width: 150, chevron: true)
                    } else {
                        Picker("", selection: Binding(get: { modes[id] ?? "ranked" }, set: { modes[id] = $0 })) {
                            Text(model.t("champion_form.ranked")).tag("ranked"); Text(model.t("champion_form.normal")).tag("normal"); Text(model.t("checkup.mode_bench")).tag("bench")
                        }
                        .labelsHidden().frame(width: 150)
                        .accessibilityLabel("\(model.t("champion_form.mode")) \(c["name"].str)")
                    }
                }
            }
            Notice(tone: over ? .amber : .plain, symbol: over ? "info.circle" : "checkmark",
                   title: over ? model.t("deadlines.capacity_over", ["planned": planned + pace, "capacity": capacity]) : model.t("deadlines.capacity_line", ["planned": planned + pace, "capacity": capacity])) {
                NumberText(value: capacity, range: 1...80) { capacity = $0 }.help(model.t("settings.capacity"))
            }
            let hints = recap["hints"].list
            if !hints.isEmpty {
                Text(model.t("checkup.hints")).font(.body(13, .semibold)).foregroundStyle(p.ivory.color).padding(.top, 6)
                ForEach(Array(hints.enumerated()), id: \.offset) { i, h in
                    if !hintDone.contains(i) {
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles").foregroundStyle(p.gold.color)
                            Text(h["text"].str).font(.body(13.5)).foregroundStyle(p.ivory.color)
                            Spacer()
                            if h["kind"].str == "lower_goal" {
                                Button(model.t("checkup.accept")) { goals[h["champion_id"].str] = h["value"].i; hintDone.insert(i) }.arenaButton(.plain, .sm)
                            }
                            Button(model.t("checkup.ignore")) { hintDone.insert(i) }.arenaButton(.ghost, .sm)
                        }
                        .padding(12)
                        .background(p.gold.color(0.05), in: RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.line, lineWidth: 1))
                    }
                }
            }
            FieldBox(label: model.t("checkup.plan_main")) {
                if snap {
                    VStack(alignment: .leading, spacing: 8) {
                        SnapField(text: model.state["open_tasks"].list.first { $0["id"].str == mainQuest }?["title"].str ?? model.t("checkup.no_main"), chevron: true)
                        SnapField(text: model.t("checkup.new_main_placeholder"), dim: true, height: 40)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("", selection: $mainQuest) {
                            Text(model.t("checkup.no_main")).tag("")
                            ForEach(model.state["open_tasks"].list, id: \.self["id"].str) { q in Text(q["title"].str).tag(q["id"].str) }
                        }
                        .labelsHidden()
                        .disabled(!typedMain.isEmpty)
                        .opacity(typedMain.isEmpty ? 1 : 0.5)
                        HStack(spacing: 8) {
                            ArenaField(placeholder: model.t("checkup.new_main_placeholder"), text: $newMain)
                            if !typedMain.isEmpty {
                                Picker("", selection: Binding(get: { newMainChampion.isEmpty ? defaultMainChampion : newMainChampion },
                                                              set: { newMainChampion = $0 })) {
                                    ForEach(model.activeChampions, id: \.self["id"].str) { c in Text(c["name"].str).tag(c["id"].str) }
                                }
                                .labelsHidden()
                                .frame(width: 180)
                                .help(model.t("checkup.new_main_add"))
                            }
                        }
                    }
                }
            }
            .padding(.top, 6)
        }
    }

    /// checkupShifts() in overlays.js: next week's shifts and the healthy-week check.
    @ViewBuilder private var shifts: some View {
        let days = Array(schedData["days"].list.prefix(7))
        if !days.isEmpty {
            let n = schedDraft.count
            let set = days.filter { $0["is_set"].on }.count
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(model.t("checkup.plan_shifts", ["date": Fmt.shortDate(schedWeek)])).font(.body(13, .semibold)).foregroundStyle(p.ivory.color)
                    Spacer()
                    if n > 0 {
                        Chip(n == 1 ? model.t("schedule.unsaved_one") : model.t("schedule.unsaved", ["n": n]), tone: .warn)
                        Button { Task { await saveShifts() } } label: { HStack { Image(systemName: "checkmark"); Text(model.t("checkup.save_shifts")) } }
                            .arenaButton(.gold, .sm).writes(model)
                    } else {
                        Text(model.t("checkup.schedule_count", ["n": set])).font(.body(13)).foregroundStyle(p.faint.color)
                    }
                }
                HStack(spacing: 6) {
                    ForEach(days, id: \.self["date"].str) { d in
                        let date = d["date"].str
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(Fmt.weekdayName(date).prefix(3)).font(.body(12, .semibold)).foregroundStyle(p.ivory.color)
                                Spacer()
                                Text(Fmt.shortDate(date)).font(.body(11)).foregroundStyle(p.faint.color)
                            }
                            // 2 x 2, like the Schedule page (.sd-types).
                            Grid(horizontalSpacing: 3, verticalSpacing: 3) {
                                GridRow { shiftButton(d, "am"); shiftButton(d, "pm") }
                                GridRow { shiftButton(d, "full"); shiftButton(d, "off") }
                            }
                            Text(model.t("schedule.bed", ["time": d["bedtime"].str])).font(.body(10.5)).foregroundStyle(p.slate.color)
                            Text(model.t("schedule.sleep", ["h": fmtHours(d["sleep_after"].n)])).font(.body(10.5)).foregroundStyle(d["short_after"].on ? p.amberInk : p.slate.color)
                        }
                        .padding(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(p.lacquer.color(d["is_set"].on ? 1 : 0.5), in: RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(schedDraft.has(date) ? p.amber.color(0.6) : p.lineSoft,
                                                                                style: StrokeStyle(lineWidth: 1, dash: schedDraft.has(date) ? [4, 3] : [])))
                    }
                }
                Text(model.t("checkup.shifts_hint")).font(.body(12)).foregroundStyle(p.faint.color)
                if schedData["health"][0].on {
                    HealthPanel(h: schedData["health"][0], blocked: n > 0, apply: { id in await applyShifts(id) },
                                reload: { schedData = (try? await model.engine?.schedule(schedWeek)) ?? schedData })
                }
            }
            .padding(.bottom, 8)
        }
    }

    private func setShift(_ date: String, _ type: String) async {
        // The saved days, taken while there is no draft yet (then the data is the saved schedule).
        if schedSaved.isEmpty { for d in schedData["days"].list { schedSaved[d["date"].str] = d } }
        let saved = schedSaved[date]
        let same = saved.map { $0["is_set"].on && $0["type"].str == type && !$0["custom"].on } ?? false
        if same { schedDraft[date] = nil } else { schedDraft[date] = ["type": .string(type)] }
        await previewShifts()
    }

    private func draftDays() -> [JSON] { schedDraft.pairs.map { date, d in ["date": .string(date), "type": d["type"]] } }

    private func previewShifts() async {
        guard let e = model.engine else { return }
        let days = draftDays()
        if days.isEmpty { schedData = (try? await e.schedule(schedWeek)) ?? schedData; return }
        let res = await e.perform("/api/schedule/preview", ["week_start": .string(schedWeek), "days": .array(days)])
        if res.status == 200 { schedData = res.body }
    }

    private func shiftButton(_ d: JSON, _ ty: String) -> some View {
        let on = d["is_set"].on && d["type"].str == ty
        return Button { Task { await setShift(d["date"].str, ty) } } label: {
            Text(model.t("schedule.types_short.\(ty)")).font(.body(11.5, .medium)).lineLimit(1)
                .frame(maxWidth: .infinity).frame(height: 24)
                .foregroundStyle(on ? p.goldInk.color : p.slate.color)
                .background(on ? AnyShapeStyle(p.gold.color) : AnyShapeStyle(p.well.color), in: RoundedRectangle(cornerRadius: 3))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.95))
        .accessibilityAddTraits(on ? .isSelected : [])
        .writes(model)
    }

    private func saveShifts() async {
        let days = draftDays()
        guard !days.isEmpty else { return }
        guard await model.post("/api/schedule/week", ["week_start": .string(schedWeek), "days": .array(days)]) != nil else { return }
        schedDraft = JSONObject()
        schedSaved = [:]
        schedData = (try? await model.engine?.schedule(schedWeek)) ?? schedData
        model.toast(model.t("checkup.shifts_saved"))
    }

    private func applyShifts(_ id: String?) async {
        let picked = schedData["health"][0]["suggestions"].list.filter { id == nil || $0["id"].str == id }
        guard !picked.isEmpty else { return }
        guard await model.post("/api/schedule/apply", ["items": .array(picked.map { ["kind": $0["kind"], "date": $0["date"]] })]) != nil else { return }
        schedData = (try? await model.engine?.schedule(schedWeek)) ?? schedData
        model.toast(model.t("schedule.health.applied"))
    }

    /// Skipping the plan drops unsaved shifts; skipping the last step closes.
    private func skip() async {
        if step == 3 { model.sheet = nil; return }
        if step == 2 && !schedDraft.isEmpty { schedDraft = JSONObject(); schedSaved = [:]; await previewShifts() }
        step += 1
    }

    private func shiftsSummary() -> String {
        let h = schedData["health"][0]
        if !h.on { return model.t("checkup.schedule_count", ["n": model.state.at("schedule.next_week_set").i]) }
        let status = h["status"].str == "healthy" ? model.t("schedule.health.healthy")
            : h["status"].str == "planned" ? model.t("schedule.health.planned_short")
            : h["to_fix"].i == 1 ? model.t("schedule.health.fix_one") : model.t("schedule.health.fix_many", ["n": h["to_fix"].i])
        return model.t("checkup.shifts_summary", ["n": h["days_set"].i, "status": status])
    }

    // MARK: Commit

    /// The new quest's text, trimmed ("" when nothing was typed).
    private var typedMain: String { newMain.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// A typed quest goes to the Champion of the quest picked above, or the first active one.
    private var defaultMainChampion: String {
        let picked = model.state["open_tasks"].list.first { $0["id"].str == mainQuest }?["champion_id"].str
        return picked ?? model.activeChampions.first?["id"].str ?? ""
    }

    private func commit(_ champs: [JSON]) -> some View {
        let mq = model.state["open_tasks"].list.first { $0["id"].str == mainQuest }
        return DecoFrame(tone: .quiet) {
            VStack(alignment: .leading, spacing: 10) {
                Text(model.t("checkup.commit_title")).font(.body(13, .semibold)).foregroundStyle(p.gold.color)
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                    GridRow { Text(model.t("checkup_card.change")).foregroundStyle(p.faint.color); Text(change.isEmpty ? "—" : change) }
                    GridRow { Text(model.t("checkup_card.main")).foregroundStyle(p.faint.color); Text(!typedMain.isEmpty ? typedMain : mq?["title"].str ?? model.t("checkup.no_main")) }
                    GridRow { Text(model.t("checkup.plan_schedule")).foregroundStyle(p.faint.color); Text(shiftsSummary()) }
                    GridRow {
                        Text(model.t("checkup_card.goals")).foregroundStyle(p.faint.color)
                        FlowRow(spacing: 6) {
                            ForEach(champs, id: \.self["id"].str) { c in
                                let m = modes[c["id"].str] ?? "ranked"
                                Chip("\(c["name"].str): \(m == "bench" ? model.t("checkup.mode_bench") : m == "normal" ? model.t("champion_form.normal") : "\(goals[c["id"].str] ?? 0)")")
                            }
                        }
                    }
                }
                .font(.body(13.5)).foregroundStyle(p.ivory.color)
            }
        }
    }

    private func commitNow(_ champs: [JSON]) async {
        await saveShifts()
        let plans: [JSON] = champs.map { c in
            ["champion_id": c["id"], "weekly_goal": .int(goals[c["id"].str] ?? c["weekly_goal"].i), "mode": .string(modes[c["id"].str] ?? "ranked")]
        }
        var mainID = mainQuest
        var mainTitle = model.state["open_tasks"].list.first { $0["id"].str == mainQuest }?["title"].str ?? ""
        if !typedMain.isEmpty {
            // The typed quest is made now, so the Checkup can name it as the Main Quest.
            let cid = newMainChampion.isEmpty ? defaultMainChampion : newMainChampion
            guard let made = await model.post("/api/tasks", ["title": .string(typedMain), "champion_id": cid.isEmpty ? .null : .string(cid)]),
                  made["task"]["id"].on else { return }
            mainID = made["task"]["id"].str
            mainTitle = typedMain
            mainQuest = mainID
            newMain = ""
        }
        let body: JSON = [
            "week_start": recap["week_start"], "worked_note": .string(worked), "blocked_note": .string(blocked),
            "change_note": .string(change), "prev_change_helped": .string(prevHelped),
            "main_quest_id": mainID.isEmpty ? .null : .string(mainID), "main_quest_title": .string(mainTitle),
            "champion_plans": .array(plans), "capacity": .int(capacity),
        ]
        if let r = await model.post("/api/checkup/submit", body) {
            model.sheet = nil
            model.toast(model.t("checkup.reward", ["cp": model.rules.at("care_points.weekly_checkup").i]), undo: r["action"]["id"].string)
        }
    }
}
