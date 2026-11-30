// Today (static/js/views/today.js): the task ledger first, the game board beside it.
// The hero holds the Main Quest with its first step and the gold Start match button.

import ArenaCore
import SwiftUI

/// The symbol of each care action. Only the ones you log by hand get a button (AppModel.careActions,
/// rules.json care_manual): a recall break counts when you finish a break, a planned rest day on its day.
let CARE_SYMBOLS: [String: String] = [
    "workout_or_run": "figure.run", "meal_outside_people": "person.2", "sleep_in_window": "moon.stars",
    "planned_rest_day": "leaf", "recall_break_finished": "cup.and.saucer",
]

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let today = model.today
        VStack(alignment: .leading, spacing: 0) {
            // Capture is in the top bar of every page (TopBar in Shell.swift).
            PageHead(title: model.t("home.title"), sub: model.t("home.date_line", ["weekday": Fmt.weekdayName(today), "date": Fmt.longDate(today)])) { EmptyView() }
            .overlay(alignment: .bottomLeading) { EmptyView() }
            VStack(alignment: .leading, spacing: 6) {
                DayLine()
                WhisperLine()
            }
            .padding(.top, -14).padding(.bottom, 22)

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 28) {
                    main.frame(minWidth: 560)
                    board.frame(width: 340)
                }
                VStack(alignment: .leading, spacing: 28) { main; board }
            }
        }
    }

    @ViewBuilder private var main: some View {
        let s = model.state
        let champs = model.activeChampions
        VStack(alignment: .leading, spacing: 0) {
            TodayNotices()
            if s["rank_recalibration"].on { RankRecalibrationNote(note: s["rank_recalibration"]).padding(.bottom, 22) }
            if s["pinned_checkup"].on { PinnedPlan(plan: s["pinned_checkup"]).padding(.bottom, 22) }
            if champs.isEmpty { EmptyHero() } else { Hero() }
            if !champs.isEmpty {
                UpNext().padding(.top, 36)
                ShutdownPrompt()
                MoodCheck()
                Roster().padding(.top, 36)
            }
        }
    }

    private var board: some View {
        DecoFrame(tone: .quiet, padding: EdgeInsets(top: 4, leading: 22, bottom: 8, trailing: 22)) {
            VStack(alignment: .leading, spacing: 0) {
                StreakSection()
                BoardDivider()
                BalanceSection()
                BoardDivider()
                VitalitySection()
                if model.state.at("focus.today_minutes").i > 0 { BoardDivider(); FocusSection() }
                if !model.state["deadlines"].list.filter({ !$0["is_done"].on }).isEmpty { BoardDivider(); DeadlineMini() }
                BoardDivider()
                LogSection()
            }
        }
    }
}

struct BoardDivider: View {
    @Environment(\.palette) private var p
    var body: some View { Rectangle().fill(p.lineSoft).frame(height: 1) }
}

/// Today's shift and tonight's bedtime, from the Schedule.
struct DayLine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let d = model.state.at("schedule.today")
        let work = d["type"].str != "off"
        let shift: String = d["is_set"].on
            ? (work ? model.t("home.shift_times", ["shift": model.t("schedule.types_long.\(d["type"].str)"), "start": d["start"].str, "end": d["end"].str])
                : model.t("schedule.types_long.off"))
            : model.t("schedule.today_unset")
        HStack(spacing: 8) {
            Image(systemName: work ? "briefcase" : "leaf").font(.system(size: 12)).foregroundStyle(p.gold.color)
            Text(model.t("schedule.today_line", ["shift": shift, "bed": d["bedtime"].str, "wake": d["next_wake"].str]))
                .font(.body(13.5)).foregroundStyle(p.slate.color)
            Button(d["is_set"].on ? model.t("common.edit") : model.t("schedule.set_link")) { model.show(.schedule) }
                .buttonStyle(.plain).font(.body(13.5)).foregroundStyle(d["is_set"].on ? p.faint.color : p.goldHi.color)
        }
        // The week's whisper is WhisperLine's alone (today.js dayLine has none). It showed here
        // too, so in every campaign season Today said the whisper twice (found November 25, 2026,
        // drawing the seasons ahead of time).
    }
}

// MARK: - Notices

/// The campaign's line for this week, under the day line (today.js whisperLine).
struct WhisperLine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let cur = model.state.at("campaign.current")
        if cur["whisper"].on {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "pencil.line").font(.system(size: 12)).foregroundStyle(p.gold.color)
                Text(cur["whisper"].str).font(.system(size: 16.5, weight: .semibold, design: .serif)).foregroundStyle(p.slate.color)
                Button(cur["name"].str) { model.pageData["season_tab"] = .string("story"); model.show(.season) }
                    .buttonStyle(.plain).font(.body(12.5)).foregroundStyle(p.faint.color).fixedSize()
            }
        }
    }
}

struct TodayNotices: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let s = model.state
        let list = notices(s)
        if !list.isEmpty {
            VStack(spacing: 10) { ForEach(Array(list.enumerated()), id: \.offset) { _, v in v } }
                .padding(.bottom, 22)
        }
    }

    private func notices(_ s: JSON) -> [AnyView] {
        var out: [AnyView] = []
        let rules = model.rules
        if s["clash"].on {
            out.append(AnyView(Notice(tone: .hex, symbol: "bolt.shield", title: model.t("clash.active", ["name": s.at("clash.deadline_title")]),
                                      bodyText: model.t("clash.active_body", ["days": max(0, s.at("clash.days_left").i)])) {
                Button(model.t("nav.deadlines")) { model.show(.deadlines) }.arenaButton(.plain, .sm)
            }))
        } else if s.at("recovery.active").on {
            out.append(AnyView(Notice(tone: .sage, symbol: "leaf", title: model.t("clash.recovery", ["date": Fmt.shortDate(s.at("recovery.end").str)]))))
        }
        // The day's calm note from the wellbeing check (WellbeingViews.swift): one a day at most.
        if let note = model.calmNote { out.append(AnyView(CalmNoteView(note: note))) }
        // A chapter that opened and has not been read on this Mac yet (today.js chapterNotice).
        let cur = s.at("campaign.current")
        if cur.on, let ch = cur["chapters"].list.reversed().first(where: { !Seen.isRead(cur["key"].str, $0["n"].i) }) {
            out.append(AnyView(Notice(tone: .lore, symbol: "book", title: model.t("campaign.chapter_new", ["title": ch["title"].str]), bodyText: cur["name"].str) {
                Button(model.t("campaign.chapter_read")) { model.sheet = .chapter(key: cur["key"].str, n: ch["n"].i) }.arenaButton(.gold, .sm)
            }))
        }
        // A Champion past its Target End Date (November 30, 2026): retire it with its final rank, or
        // pick a new end date. Its rank keeps counting until you choose.
        for c in s["champions"].list where c.at("horizon.over").on {
            let name = c["name"].str
            out.append(AnyView(Notice(symbol: "flag.checkered", title: model.t("horizon.over_title", ["name": name]),
                                      bodyText: model.t("horizon.over_body", ["date": Fmt.longDate(c.at("horizon.end").str), "rank": c.at("rank.display_name").str])) {
                HStack(spacing: 6) {
                    Button(model.t("champions.retire")) {
                        model.confirm(title: model.t("champions.retire"), body: model.t("champions.retire_confirm", ["name": name]), confirm: model.t("champions.retire")) {
                            if await model.post("/api/champions/update", ["id": c["id"], "is_retired": true]) != nil {
                                model.toast(model.t("champions.retired", ["name": name]))
                            }
                        }
                    }.arenaButton(.plain, .sm).writes(model)
                    Button(model.t("horizon.new_end_date")) { model.sheet = .champion(id: c["id"].str) }.arenaButton(.ghost, .sm).writes(model)
                }
            }))
        }
        let sc = s["schedule"]
        let week = sc.at("health.this_week")
        if sc["today_rest"].on {
            // The rest day's CP counts by itself (the ledger's refresh_auto_rest_days); a match ends it.
            let cp = sc["today_rest_cp"].i
            let body = cp > 0 ? model.t("schedule.notice.rest_counted", ["cp": cp]) : model.t("schedule.notice.rest_ended")
            out.append(AnyView(Notice(tone: .sage, symbol: "leaf", title: model.t("schedule.notice.rest_title"), bodyText: body) {
                Button(model.t("schedule.notice.move_rest")) { model.show(.schedule) }.arenaButton(.ghost, .sm)
            }))
        } else if !week.at("rest.ok").on, week.at("rest_plan.best").str == model.today {
            // The rest planner picked today and no rest day is planned yet this week.
            out.append(AnyView(Notice(tone: .sage, symbol: "leaf", title: model.t("schedule.notice.rest_suggest_title"), bodyText: model.t("schedule.notice.rest_suggest_body")) {
                Button(model.t("schedule.notice.rest_today")) {
                    Task {
                        if let r = await model.post("/api/rest-day/set", ["date": .string(model.today)]) {
                            model.toast(model.t("schedule.rest_pick.done_set", ["day": model.t("common.today")]), undo: r["action"]["id"].string)
                        }
                    }
                }
                .arenaButton(.plain, .sm).writes(model)
                Button(model.t("schedule.notice.pick_day")) { model.show(.schedule) }.arenaButton(.ghost, .sm)
            }))
        }
        let d = sc["today"]
        if d["short_after"].on {
            out.append(AnyView(Notice(tone: .amber, symbol: "moon", title: model.t("schedule.notice.short_title", ["h": hoursText(d["sleep_after"].n)]),
                                      bodyText: model.t("schedule.notice.short_body", ["bed": d["bedtime"].str, "wake": d["next_wake"].str, "guard": rules.at("limits.bedtime_cutoff_hours")]))))
        }
        let next = sc.at("health.next_week")
        if next.on, next["days_set"].i > 0, next["to_fix"].i > 0, !s["is_checkup_ready"].on {
            out.append(AnyView(Notice(symbol: "calendar", title: next["to_fix"].i == 1 ? model.t("schedule.notice.next_fix_one") : model.t("schedule.notice.next_fix_many", ["n": next["to_fix"].i])) {
                Button(model.t("schedule.notice.open")) { model.show(.schedule) }.arenaButton(.plain, .sm)
            }))
        }
        if s["pending_recap"].on {
            out.append(AnyView(Notice(symbol: "trophy", title: model.t("season.pending")) {
                Button(model.t("season.play_recap")) { playRecap(model, s["pending_recap"].str) }.arenaButton(.plain, .sm)
            }))
        }
        if s["is_checkup_ready"].on {
            out.append(AnyView(Notice(symbol: "calendar.badge.checkmark", title: model.t("checkup_card.ready"), bodyText: model.t("checkup_card.ready_body")) {
                Button(model.t("checkup_card.open")) { model.sheet = .checkup }.arenaButton(.plain, .sm).writes(model)
            }))
        }
        if s.at("balance.overload_warning").on {
            let bal = rules["balance"]
            let body = model.t("overload.body", ["pct": Int(bal["overload_warning_cp_percent"].n.rounded()), "weeks": bal["overload_consecutive_weeks"].i,
                                                 "cp": rules.at("care_points.planned_rest_day").i])
            out.append(AnyView(Notice(tone: .amber, symbol: "leaf", title: model.t("overload.title"), bodyText: body) {
                HStack(spacing: 6) {
                    // A free shield now; then pick the day on the Schedule: its CP comes on the day itself.
                    Button(model.t("overload.accept")) {
                        Task { if await model.post("/api/care/rest-day") != nil { model.toast(model.t("overload.done")); model.show(.schedule) } }
                    }
                        .arenaButton(.plain, .sm).writes(model)
                    Button(model.t("overload.dismiss")) { Task { await model.post("/api/overload/dismiss") } }.arenaButton(.ghost, .sm).writes(model)
                }
            }))
        }
        if s.at("season.is_finals").on {
            out.append(AnyView(Notice(symbol: "flag", title: model.t("home.finals", ["days": s.at("season.days_left").i, "n": s.at("season.number").i]))))
        }
        if s.at("backup_reminder.due").on { out.append(AnyView(BackupNotice(b: s["backup_reminder"]))) }
        if Int(model.today.dropFirst(5).prefix(2)) == 1, s.at("settings.year_goal").on {
            out.append(AnyView(Notice(symbol: "target", title: model.t("home.year_goal"), bodyText: s.at("settings.year_goal").str)))
        }
        return out
    }
}

/// "6.5" hours, like fmtHours in schedule.js.
func hoursText(_ h: Double) -> String { jsNumber((h * 10).rounded() / 10) }

/// Time Machine reminder: only when you turned it on and the last backup is old. Quiet on purpose.
struct BackupNotice: View {
    var b: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let since = b.at("at_stake.since").on ? Fmt.shortDate(b.at("at_stake.since").str) : ""
        let text = b["last_backup"].on
            ? model.t("backup.body", ["days": b["days_since"].i, "matches": b.at("at_stake.matches").i, "since": since])
            : model.t("backup.body_never", ["matches": b.at("at_stake.matches").i, "since": since])
        Notice(symbol: "externaldrive.badge.timemachine", title: b["last_backup"].on ? model.t("backup.title") : model.t("backup.title_never"), bodyText: text,
               badge: b["reward"].i > 0 ? model.t("backup.reward", ["n": b["reward"].i]) : nil) {
            HStack(spacing: 6) {
                Button { Task { if let r = await model.post("/api/backup/confirm") { model.toast(r["reward"].i > 0 ? model.t("backup.noted", ["n": r["reward"].i]) : model.t("backup.noted_plain"), undo: r["action"]["id"].string) } } } label: {
                    HStack(spacing: 6) { Image(systemName: "checkmark"); Text(model.t("backup.done")) }
                }.arenaButton(.gold, .sm).writes(model)
                Button(model.t("backup.later")) { Task { if let r = await model.post("/api/backup/snooze") { model.toast(model.t("backup.snoozed", ["date": Fmt.shortDate(r["snoozed_until"].str)])) } } }.arenaButton(.ghost, .sm).writes(model)
                Button(model.t("backup.off")) { Task { if await model.post("/api/settings", ["tm_reminder": false]) != nil { model.toast(model.t("backup.turned_off")) } } }.arenaButton(.ghost, .sm).writes(model)
            }
        }
    }
}

/// Rank revamp: shown once after the update. The ranks were recomputed from the full event log
/// under the new rules, so each Champion's rank may move once; this says how, then goes away.
struct RankRecalibrationNote: View {
    var note: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        DecoFrame(tone: .quiet, padding: EdgeInsets(top: 16, leading: 20, bottom: 16, trailing: 20)) {
            VStack(alignment: .leading, spacing: 10) {
                Text(model.t("recalibration.title")).font(.body(13, .semibold)).foregroundStyle(p.gold.color)
                Text(model.t("recalibration.body")).font(.body(13.5)).foregroundStyle(p.ivory.color)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(note["champions"].list.enumerated()), id: \.offset) { _, c in
                        if let now = model.champion(c["id"].str) {
                            HStack(spacing: 10) {
                                Text(c["name"].str).font(.body(13.5, .semibold)).foregroundStyle(p.ivory.color).frame(width: 150, alignment: .leading)
                                Text(c["rank"].str).font(.body(13.5)).foregroundStyle(p.faint.color)
                                Image(systemName: "arrow.right").font(.system(size: 11)).foregroundStyle(p.faint.color)
                                Crest(tier: now["rank"]["crest_tier"].str, size: 20)
                                Text(now["rank"]["display_name"].str).font(.body(13.5, .semibold)).foregroundStyle(p.goldHi.color)
                            }
                        }
                    }
                }
                HStack {
                    Text(model.t("recalibration.log_safe")).font(.body(12.5)).foregroundStyle(p.faint.color)
                    Spacer()
                    Button(model.t("recalibration.ok")) {
                        Task { if await model.post("/api/rank-recalibration/seen") != nil { await model.reloadPageData() } }
                    }
                    .arenaButton(.plain, .sm).writes(model)
                }
            }
        }
    }
}

struct PinnedPlan: View {
    var plan: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        DecoFrame(tone: .quiet, padding: EdgeInsets(top: 16, leading: 20, bottom: 16, trailing: 20)) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(plan["is_next_week"].on ? model.t("checkup_card.plan_next") : model.t("checkup_card.plan_title"))
                        .font(.body(13, .semibold)).foregroundStyle(p.gold.color)
                    Spacer()
                    Text(Fmt.shortDate(plan["plan_week"].str)).font(.body(12.5)).foregroundStyle(p.faint.color)
                }
                HStack(spacing: 18) {
                    if plan["change_note"].on { Text.join(Text("\(model.t("checkup_card.change")): ").foregroundStyle(p.faint.color), Text(plan["change_note"].str)) }
                    if plan["main_quest_title"].on { Text.join(Text("\(model.t("checkup_card.main")): ").foregroundStyle(p.faint.color), Text(plan["main_quest_title"].str)) }
                }
                .font(.body(13.5)).foregroundStyle(p.ivory.color)
                let goals = plan["goals"].list.filter { $0["name"].on }
                if !goals.isEmpty {
                    FlowRow(spacing: 8) {
                        ForEach(Array(goals.enumerated()), id: \.offset) { _, g in
                            let v = g["mode"].str == "bench" ? model.t("checkup.mode_bench") : g["mode"].str == "normal" ? model.t("champion_form.normal") : g["weekly_goal"].str
                            Chip("\(g["name"].str): \(v)")
                        }
                    }
                }
            }
        }
    }
}

// MARK: - The hero

/// The quiet stepped sunburst in the corner of the Main Quest frame.
struct HeroDeco: View {
    var body: some View {
        Canvas { ctx, sz in
            let s = sz.width / 300
            ctx.scaleBy(x: s, y: s)
            var rays = Path()
            for i in 0..<13 {
                let a = Double.pi * (0.5 + Double(i) / 12)
                rays.move(to: CGPoint(x: 150, y: 150)); rays.addLine(to: CGPoint(x: 150 + cos(a) * 150, y: 150 + sin(a) * 150))
            }
            ctx.stroke(rays, with: .color(Color(hex: "#C8AA6E", 0.13)), lineWidth: 1 / s)
            for r in [60.0, 96, 132] {
                ctx.stroke(Path(ellipseIn: CGRect(x: 150 - r, y: 150 - r, width: 2 * r, height: 2 * r)), with: .color(Color(hex: "#C8AA6E", 0.12)), lineWidth: 1 / s)
            }
        }
        .frame(width: 300, height: 300)
        .offset(x: 110, y: -150)
        .allowsHitTesting(false)
    }
}

struct Hero: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let s = model.state
        let q: JSON? = s["main_quest"].on ? s["main_quest"] : s["today_quests"].list.first { !$0["is_main_quest"].on }
        let isMain = q?["is_main_quest"].on ?? false
        let champ = q.flatMap { model.champion($0["champion_id"].str) } ?? model.activeChampions.first
        let step = q?["physical_action"].on == true ? q!["physical_action"].str : s["last_shutdown_note"].str
        let fromNote = !(q?["physical_action"].on ?? false) && s["last_shutdown_note"].on
        let prime = s["is_prime_hours"].on
        var lines: [String] = []
        if s.at("schedule.today_rest").on { lines.append(model.t("schedule.notice.rest_hero")) } else if s["today_is_busy"].on { lines.append(model.t("home.busy_today")) }
        if s.at("focus.limit_reached").on { lines.append(model.t("home.focus_limit", ["hours": s.at("focus.daily_limit_hours")])) }
        else if s["in_sleep_window"].on { lines.append(model.t("home.sleep_window")) }

        return DecoFrame(fill: AnyShapeStyle(LinearGradient(colors: [p.raised.color, p.lacquer.color], startPoint: UnitPoint(x: 0.2, y: 0), endPoint: UnitPoint(x: 0.8, y: 1))),
                         padding: EdgeInsets(top: 26, leading: 28, bottom: 24, trailing: 28)) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Text(q != nil ? (isMain ? model.t("home.main_quest") : model.t("home.up_next")) : model.t("home.main_quest"))
                        .font(.body(13, .semibold)).foregroundStyle(p.gold.color)
                    if let champ {
                        Chip { Dot(color: Color(hex: champ["color"].str)); Text(champ["name"].str) }
                        if champ["placements_left"].i > 0 { Chip(model.t("home.placements", ["n": champ["placements_left"].i]), tone: .gold) }
                    }
                }
                .padding(.bottom, 14)
                Text(q?["title"].str ?? model.t("home.no_quests"))
                    .font(.body(25, .semibold)).foregroundStyle(p.ivory.color).frame(maxWidth: 560, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                if q != nil || !step.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "shoeprints.fill").font(.system(size: 12)).foregroundStyle(p.gold.color)
                        if step.isEmpty {
                            Text(model.t("home.no_first_step"))
                        } else {
                            Text.join(Text("\(model.t("home.first_step")): ").bold(), Text(step), Text(fromNote ? " (\(model.t("home.landing_from").lowercased()))" : "").foregroundStyle(p.faint.color))
                        }
                    }
                    .font(.body(14.5)).foregroundStyle(p.slate.color).padding(.top, 14)
                }
                ForEach(lines, id: \.self) { l in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "info.circle").font(.system(size: 12)).foregroundStyle(p.gold.color)
                        Text(l)
                    }.font(.body(14.5)).foregroundStyle(p.slate.color).padding(.top, 10)
                }
                HStack(spacing: 10) {
                    if let champ {
                        Button { model.startMatch(champion: champ["id"].str, task: q?["id"].str) } label: {
                            HStack(spacing: 8) { Image(systemName: "play.fill"); Text(model.t("home.start_match")); Kbd(key: "Space", onGold: true) }
                        }
                        .arenaButton(.gold, .lg, prime: prime).writes(model)
                    }
                    if let q {
                        Button { Task { await model.completeQuest(q["id"].str) } } label: { HStack(spacing: 8) { Image(systemName: "checkmark"); Text(model.t("common.done")) } }
                            .arenaButton(.plain, .lg).writes(model)
                        if !isMain {
                            Button { Task { await model.makeMain(q["id"].str) } } label: { HStack(spacing: 8) { Image(systemName: "star"); Text(model.t("home.pick_main")) } }
                                .arenaButton(.ghost, .lg).writes(model)
                        }
                        IconButton(symbol: "square.and.pencil", label: model.t("common.edit")) { model.sheet = .quest(id: q["id"].str, champion: nil) }
                    } else {
                        Button { model.sheet = .quest(id: nil, champion: nil) } label: { HStack(spacing: 8) { Image(systemName: "plus"); Text(model.t("home.add_quest")) } }
                            .arenaButton(.plain, .lg).writes(model)
                    }
                    if prime, s["prime"].on {
                        HStack(spacing: 6) { Image(systemName: "bolt.fill"); Text(model.t("home.prime_now", ["end": s.at("prime.end").str])) }
                            .font(.body(13, .medium)).foregroundStyle(p.goldHi.color)
                    }
                }
                .padding(.top, 22)
            }
        }
        .background(alignment: .topTrailing) { HeroDeco().clipped() }
        .clipShape(DecoShape())
    }
}

struct EmptyHero: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        DecoFrame(padding: EdgeInsets(top: 26, leading: 28, bottom: 24, trailing: 28)) {
            VStack(alignment: .leading, spacing: 10) {
                Text(model.t("home.empty_action")).font(.body(13, .semibold)).foregroundStyle(p.gold.color)
                Text(model.t("home.empty_title")).font(.body(25, .semibold)).foregroundStyle(p.ivory.color)
                Text(model.t("home.empty_body")).font(.body(14.5)).foregroundStyle(p.slate.color)
                Button { model.sheet = .champion(id: nil) } label: { HStack { Image(systemName: "plus"); Text(model.t("home.empty_action")) } }
                    .arenaButton(.gold, .lg).writes(model).padding(.top, 12)
            }
        }
    }
}

// MARK: - Up next, shutdown, roster

struct UpNext: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        @Bindable var model = model
        let s = model.state
        let hero: JSON? = s["main_quest"].on ? s["main_quest"] : s["today_quests"].list.first { !$0["is_main_quest"].on }
        let all = s["open_tasks"].list.filter { hero == nil || $0["id"].str != hero!["id"].str }
        let low = s["low_decision_mode"].on
        let list = low ? [] : (model.showAllQuests ? all : Array(all.prefix(3)))
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: model.t("home.up_next")) {
                HStack(spacing: 6) {
                    Button { Task { await model.post("/api/settings", ["low_decision_mode": .bool(!low)]) } } label: {
                        HStack(spacing: 6) { if low { Image(systemName: "checkmark") }; Text(model.t("home.low_decision")) }
                    }.arenaButton(.ghost, .sm).help(model.t("settings.low_decision_hint")).writes(model)
                    Button { model.sheet = .quest(id: nil, champion: nil) } label: { HStack(spacing: 6) { Image(systemName: "plus"); Text(model.t("home.add_quest")); Kbd(key: "N") } }
                        .arenaButton(.plain, .sm).writes(model)
                }
            }
            if low {
                Text(model.t("home.low_decision_on")).font(.body(13.5)).foregroundStyle(p.slate.color)
            } else if !list.isEmpty {
                VStack(spacing: 0) {
                    Rectangle().fill(p.line).frame(height: 1)
                    ForEach(list, id: \.self["id"].str) { q in QuestRow(q: q) }
                }
            } else if hero == nil {
                Text(model.t("home.no_quests")).font(.body(14)).foregroundStyle(p.slate.color)
            }
            if !low && all.count > 3 {
                Button(model.showAllQuests ? model.t("common.hide") : model.t("home.show_all_quests", ["n": all.count])) {
                    withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3)) { model.showAllQuests.toggle() }
                }.arenaButton(.ghost, .sm).padding(.top, 8)
            }
        }
    }
}

/// One quest in a ledger: a check, the title and its details, and quick actions.
struct QuestRow: View {
    var q: JSON
    var showChampion = true
    var allowMain = true
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var hover = false
    @State var checked = false

    var body: some View {
        let c = model.champion(q["champion_id"].str)
        HStack(spacing: 14) {
            Button {
                withAnimation(.spring(duration: 0.3, bounce: 0.4)) { checked = true }
                Task { await model.completeQuest(q["id"].str) }
            } label: {
                ZStack {
                    Circle().strokeBorder(p.gold.color(0.55), lineWidth: 1.5)
                    if checked { Circle().fill(p.gold.color) }
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(checked ? p.goldInk.color : hover ? p.gold.color : .clear)
                }
                .frame(width: 22, height: 22)
                .contentShape(Circle())
            }
            .buttonStyle(PressStyle(depth: 0.88))
            .help(model.t("quests.done"))
            .writes(model)
            VStack(alignment: .leading, spacing: 2) {
                Text(q["title"].str).font(.body(14, .medium)).foregroundStyle(p.ivory.color).lineLimit(2)
                HStack(spacing: 12) {
                    if showChampion, let c { HStack(spacing: 6) { Dot(color: Color(hex: c["color"].str)); Text(c["name"].str) } }
                    if let due = dueLabel(q["due_date"].str) { Text(due.text).font(.body(12, .semibold)).foregroundStyle(due.color(p)) }
                    if q["size"].str == "large" { Text(model.t("quests.large")).foregroundStyle(p.faint.color) }
                    if q["physical_action"].on { Text(q["physical_action"].str).foregroundStyle(p.faint.color).lineLimit(1) }
                }
                .font(.body(12.5)).foregroundStyle(p.slate.color)
            }
            Spacer(minLength: 8)
            HStack(spacing: 2) {
                if allowMain && !q["is_main_quest"].on {
                    IconButton(symbol: "star", label: model.t("quests.make_main")) { Task { await model.makeMain(q["id"].str) } }
                }
                IconButton(symbol: "square.and.pencil", label: model.t("common.edit")) { model.sheet = .quest(id: q["id"].str, champion: nil) }
                IconButton(symbol: "play.fill", label: model.t("quests.start"), tint: p.gold.color) {
                    model.startMatch(champion: q["champion_id"].str, task: q["id"].str)
                }
            }
            .opacity(hover ? 1 : 0.55)
        }
        .padding(.vertical, 8).padding(.leading, 2).padding(.trailing, 4)
        .frame(minHeight: 54)
        .background(hover ? AnyShapeStyle(LinearGradient(colors: [p.gold.color(0.045), .clear], startPoint: .leading, endPoint: UnitPoint(x: 0.7, y: 0.5))) : AnyShapeStyle(Color.clear))
        .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }

    struct Due { var text: String; var kind: Int
        func color(_ p: Palette) -> Color { kind == 2 ? p.amber.color : kind == 1 ? p.goldHi.color : p.slate.color }
    }
    func dueLabel(_ due: String) -> Due? {
        guard !due.isEmpty else { return nil }
        let diff = Fmt.dayDiff(due, model.today)
        if diff < 0 { return Due(text: model.t("common.overdue"), kind: 2) }
        if diff == 0 { return Due(text: model.t("common.today"), kind: 1) }
        if diff == 1 { return Due(text: model.t("common.tomorrow"), kind: 1) }
        if diff < 7 { return Due(text: String(Fmt.weekdayName(due).prefix(3)), kind: 0) }
        return Due(text: Fmt.shortDate(due), kind: 0)
    }
}

/// The evening note: the first step for tomorrow (+5 CP).
struct ShutdownPrompt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var note = ""
    var body: some View {
        let s = model.state
        let hour = Int(s.at("now.local").str.dropFirst(11).prefix(2)) ?? 12
        if !s["shutdown_done_today"].on && !(hour < 17 && hour >= 4) {
            HStack(spacing: 14) {
                Image(systemName: "moon").font(.system(size: 19)).foregroundStyle(p.gold.color)
                VStack(alignment: .leading, spacing: 8) {
                    Text.join(Text(model.t("home.shutdown_prompt")).font(.body(14, .semibold)).foregroundStyle(p.ivory.color), Text("  " + model.t("home.shutdown_cp", ["cp": model.rules.at("care_points.shutdown_note").i, "time": s["bedtime"].str])).font(.body(12.5)).foregroundStyle(p.faint.color))
                    ArenaField(placeholder: model.t("quests.first_step_hint"), text: $note, onSubmit: { save() }, leaveOnEscape: true)
                }
                Button(model.t("common.save")) { save() }.arenaButton().writes(model)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .background(p.lacquer.color(0.7), in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.line, lineWidth: 1))
            .padding(.top, 36)
        }
    }
    private func save() {
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        Task {
            if let r = await model.post("/api/shutdown", ["note": .string(text)]) {
                note = ""
                model.toast(model.t("home.shutdown_done"), undo: r["action"]["id"].string)
            }
        }
    }
}

struct Roster: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let s = model.state
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: model.t("home.champions")) {
                HStack(spacing: 10) {
                    Text(model.t("champions.subtitle", ["active": s["active_champions_count"].i, "max": s["max_active_champions"].i]))
                        .font(.body(13)).foregroundStyle(p.slate.color)
                    Button { model.sheet = .champion(id: nil) } label: { HStack(spacing: 6) { Image(systemName: "plus"); Text(model.t("champions.create")) } }
                        .arenaButton(.plain, .sm).writes(model)
                }
            }
            VStack(spacing: 8) { ForEach(model.activeChampions, id: \.self["id"].str) { c in RosterRow(c: c) } }
        }
    }
}

@MainActor func rankHint(_ model: AppModel, _ r: JSON) -> String {
    if r["gate"].on { return gateHint(model, r["gate"]) }
    if r["is_master_ready"].on { return model.t("champion_card.master_ready") }
    if r["marks_total"].i > 0 { return model.t("champion_card.lp_to_mark", ["lp": r["lp_to_next_mark"].i]) }
    if r["next_name"].on { return model.t("champion_card.lp_to_next", ["lp": r["lp_to_next"].i, "name": r["next_name"].str]) }
    return "\(r["lp_above_tier"].i) LP"
}

/// Rank revamp: what the skill tree still needs before the rank can enter a tier. The LP
/// keeps banking meanwhile, so the rank jumps once the tree is ready.
@MainActor func gateHint(_ model: AppModel, _ g: JSON) -> String {
    let gate = model.rules.at("rank.gates").list.first { $0["tier"].str == g["tier"].str } ?? .null
    let need = model.t("champion_card.gate.\(g["need"].str)", ["tier": g["tier"].str, "n": gate["branches"].i, "pct": gate["tree_pct"].i, "fresh": gate["fresh_nodes"].i])
    return g["banked_lp"].i > 0 ? "\(need) \(model.t("champion_card.banked", ["lp": g["banked_lp"].i]))" : need
}

/// The LP time left today: matches past the daily focus limit still count, without LP.
@MainActor func lpTimeLine(_ model: AppModel) -> String {
    let f = model.state["focus"]
    let left = max(0, Int((f["daily_limit_hours"].n * 60).rounded()) - f["today_minutes"].i)
    return left > 0 ? model.t("champion_card.lp_time_left", ["min": left]) : model.t("champion_card.lp_time_used")
}

@MainActor func goalLine(_ model: AppModel, _ c: JSON) -> String {
    let frozen = c["is_frozen"].on && !c["is_clash"].on
    if c["mode"].str == "normal" { return model.t("champion_card.normal") }
    if frozen { return model.t("champion_card.frozen") }
    if c.at("weekly.met").on { return model.t("champion_card.goal_met") }
    return model.t("champion_card.this_week", ["wins": c.at("weekly.wins").i, "goal": c.at("weekly.goal").i])
}

@MainActor func streakTip(_ model: AppModel, _ ws: JSON) -> String {
    if ws["current"].i > 0 { return model.t("champion_card.streak", ["n": ws["current"].i]) }
    let best = ws["best"].i
    return best > 0 ? "\(model.t("board.streak_starts")) \(bestText(model, best))." : model.t("board.streak_starts")
}
@MainActor func bestText(_ model: AppModel, _ best: Int) -> String { best == 1 ? model.t("board.streak_best_one") : model.t("board.streak_best", ["best": best]) }

/// The weekly goal as cells in the Champion's color.
struct GoalBar: View {
    var c: JSON
    var body: some View {
        let goal = c.at("weekly.goal").i, wins = c.at("weekly.wins").i
        if goal > 0 {
            let n = max(goal, min(wins, goal + 4))
            let color = Color(hex: c["color"].str)
            HStack(spacing: 3) {
                ForEach(0..<min(n, 14), id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(i < wins ? color : color.opacity(0.14))
                        .frame(height: 6)
                        .shadow(color: i < wins && c.at("weekly.met").on ? color.opacity(0.6) : .clear, radius: 3)
                }
            }
        }
    }
}

/// A compact Champion row for Today: crest, rank, weekly goal, streak, play.
struct RosterRow: View {
    var c: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var hover = false
    var body: some View {
        let r = c["rank"]
        let frozen = c["is_frozen"].on && !c["is_clash"].on
        HStack(spacing: 14) {
            Button { model.showProfile(c["id"].str) } label: { Crest(tier: r["crest_tier"].str, size: 44) }.buttonStyle(PressStyle(depth: 0.95))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Dot(color: Color(hex: c["color"].str))
                    Button(c["name"].str) { model.showProfile(c["id"].str) }.buttonStyle(.plain).font(.body(14.5, .semibold)).foregroundStyle(p.ivory.color)
                    if c["is_clash"].on { Chip(tone: .gold) { Image(systemName: "bolt.shield"); Text(model.t("champion_card.clash")) } }
                    if frozen { FrozenChip() }
                    if c["placements_left"].i > 0 { Chip("2x", tone: .gold).help(model.t("home.placements", ["n": c["placements_left"].i])) }
                }
                HStack(spacing: 8) {
                    Text(r["display_name"].str).font(.body(12.5, .medium)).foregroundStyle(p.goldHi.color)
                    if r["marks_total"].i > 0 { Marks(on: r["marks"].i, total: r["marks_total"].i, partial: r["mark_progress"].n).scaleEffect(0.85) }
                    Text(rankHint(model, r)).font(.body(12)).foregroundStyle(p.faint.color)
                }
            }
            Spacer(minLength: 12)
            VStack(alignment: .leading, spacing: 6) {
                Text(goalLine(model, c)).font(.body(12.5)).foregroundStyle(p.slate.color)
                if c["mode"].str != "normal" && !frozen { GoalBar(c: c).frame(width: 120) }
            }
            .frame(width: 150, alignment: .leading)
            HStack(spacing: 6) { Flame(weeks: c.at("weekly_streak.current").i, base: 16); Text("\(c.at("weekly_streak.current").i)").font(.body(13, .semibold)).monospacedDigit() }
                .foregroundStyle(p.ivory.color).help(streakTip(model, c["weekly_streak"])).frame(width: 46)
            Button { model.startMatch(champion: c["id"].str) } label: { HStack(spacing: 6) { Image(systemName: "play.fill"); Text(model.t("champion_card.play")) } }
                .arenaButton(.plain, .sm).writes(model)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(p.lacquer.color(hover ? 0.9 : 0.6), in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(hover ? p.lineStrong : p.line, lineWidth: 1))
        .overlay(alignment: .leading) { Rectangle().fill(Color(hex: c["color"].str)).frame(width: 2).padding(.vertical, 10) }
        .opacity(c["is_inactive_10d"].on && !c["is_clash"].on ? 0.6 : 1)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}

// MARK: - The board

struct StreakSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let ws = model.state["weekly_streak"], ds = model.state["daily_streak"]
        VStack(alignment: .leading, spacing: 0) {
            BoardLabel(text: model.t("board.weekly_streak")) {
                // The web links this dot to the Codex chapter on streaks and shields.
                Button { model.pageData["codex_chapter"] = "streaks-shields"; model.show(.codex) } label: { HelpDot(text: model.t("glossary.streak.tooltip")) }
                    .buttonStyle(.plain)
            }
            HStack(alignment: .center, spacing: 12) {
                Flame(weeks: ws["current"].i, base: 30)
                Text.join(Text("\(ws["current"].i)").font(.display(40, bold: true)).foregroundStyle(p.ivory.color), Text(" " + (ws["current"].i == 1 ? model.t("common.week") : model.t("common.weeks"))).font(.body(14)).foregroundStyle(p.slate.color))
                    .contentTransition(.numericText())
            }
            Text(ws["current"].i == 0 ? streakTip(model, ws) : bestText(model, ws["best"].i)).font(.body(12.5)).foregroundStyle(p.faint.color).padding(.top, 2)
            WeekDots().padding(.top, 12)
            Rectangle().fill(p.line).frame(height: 1).padding(.top, 16).padding(.bottom, 12)
            MiniRow(label: model.t("board.daily_streak")) {
                Text("\(ds["current"].i) \(ds["current"].i == 1 ? model.t("common.day") : model.t("common.days"))")
            }
            MiniRow(label: model.t("board.shields")) { ShieldPips(available: ds["shields_available"].i) }
                .help(model.t("board.shields_help"))
        }
        .padding(.vertical, 18)
    }
}

struct WeekDots: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(model.state["weekly_history"].list.enumerated()), id: \.offset) { _, w in
                let met = w["met"].on, open = w["open"].on, frozen = w["frozen"].on
                let status = met ? "board.week_met" : open ? "board.week_open" : frozen ? "board.week_frozen" : "board.week_missed"
                Rectangle()
                    .fill(met ? p.gold.color : frozen ? p.hex.color(0.35) : .clear)
                    .frame(width: 10, height: 10)
                    .overlay(Rectangle().strokeBorder(met ? p.goldHi.color : open ? p.gold.color(0.6) : frozen ? p.hex.color(0.6) : p.ivory.color(0.18),
                                                      style: StrokeStyle(lineWidth: 1, dash: open && !met ? [2, 2] : [])))
                    .rotationEffect(.degrees(45))
                    .padding(2)
                    .help(model.t("board.week_tip", ["date": Fmt.shortDate(w["week_start"].str), "status": model.t(status)]))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.t("board.history_label", ["n": model.state["weekly_history"].list.count]))
    }
}

struct BoardLabel<Trailing: View>: View {
    var text: String
    @ViewBuilder var trailing: Trailing
    @Environment(\.palette) private var p
    var body: some View {
        HStack {
            Text(text).font(.body(12.5, .semibold)).foregroundStyle(p.slate.color)
            Spacer()
            trailing
        }
        .padding(.bottom, 10)
    }
}

struct MiniRow<Value: View>: View {
    var label: String
    @ViewBuilder var value: Value
    @Environment(\.palette) private var p
    var body: some View {
        HStack {
            Text(label).font(.body(13)).foregroundStyle(p.slate.color)
            Spacer()
            value.font(.body(13, .semibold)).foregroundStyle(p.ivory.color)
        }
        .padding(.vertical, 4)
    }
}

struct BalanceSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let b = model.state["balance"]
        let lp = b["weekly_lp"].n, cp = b["weekly_cp"].n, total = lp + cp
        let lpShare = total > 0 ? lp / total : 0.7
        VStack(alignment: .leading, spacing: 0) {
            BoardLabel(text: model.t("board.balance")) {
                if b["is_balanced_week"].on { Chip(tone: .good) { Image(systemName: "checkmark"); Text(model.t("board.balanced")) } }
                else if total > 0 { Text(model.t("board.balance_value", ["cp": Int(b["cp_percent"].n.rounded())])).font(.body(12.5)).monospacedDigit().foregroundStyle(p.faint.color) }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(p.track.color)
                    if total > 0 {
                        HStack(spacing: 2) {
                            Capsule().fill(p.gold.color).frame(width: max(0, g.size.width * lpShare - 1))
                            Capsule().fill(p.sage.color)
                        }
                    }
                    Rectangle().fill(p.ivory.color(0.7)).frame(width: 2, height: 14)
                        .offset(x: g.size.width * (1 - b["target_cp_percent"].n / 100) - 1)
                }
            }
            .frame(height: 8)
            .help(model.t("board.balance_target", ["target": b["target_cp_percent"], "min": b["balanced_min_percent"]]))
            HStack {
                Text(model.t("board.pursuit", ["lp": b["weekly_lp"].i]))
                Spacer()
                Text(model.t("board.care", ["cp": b["weekly_cp"].i]))
            }
            .font(.body(12.5)).monospacedDigit().foregroundStyle(p.slate.color).padding(.top, 10)
        }
        .padding(.vertical, 18)
    }
}

struct VitalitySection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let s = model.state
        if let v = s["champions"].list.first(where: { $0["is_vitality"].on }) {
            let cap = max(1, s.at("balance.daily_cp_cap").n)
            VStack(alignment: .leading, spacing: 0) {
                BoardLabel(text: "") { EmptyView() }.hidden().frame(height: 0)
                HStack {
                    Button { model.showProfile("vitality") } label: {
                        HStack(spacing: 8) { Crest(tier: v.at("rank.crest_tier").str, size: 22); Text(model.t("vitality.title")).font(.body(12.5, .semibold)) }
                    }.buttonStyle(.plain).foregroundStyle(p.slate.color)
                    Spacer()
                    Text(model.t("vitality.today", ["cp": s.at("balance.today_cp").i, "cap": Int(cap)])).font(.body(12.5)).monospacedDigit().foregroundStyle(p.faint.color)
                }
                .padding(.bottom, 10)
                Meter(value: s.at("balance.today_cp").n / cap, color: p.sage.color).padding(.bottom, 12)
                if s.at("recovery.active").on {
                    Text(model.t("vitality.recovery", ["date": Fmt.shortDate(s.at("recovery.end").str)])).font(.body(12.5)).foregroundStyle(p.faint.color).padding(.bottom, 6)
                }
                VStack(spacing: 4) {
                    ForEach(model.careActions, id: \.0) { key, symbol in CareButton(key: key, symbol: symbol) }
                }
                Text(model.t("vitality.auto_hint")).font(.body(12)).foregroundStyle(p.faint.color).padding(.top, 8)
            }
            .padding(.vertical, 18)
        }
    }
}

struct CareButton: View {
    var key: String
    var symbol: String
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var hover = false
    @State var busy = false
    var body: some View {
        Button {
            busy = true
            Task { await model.logCare(key); busy = false }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(p.sage.color).frame(width: 18)
                Text(model.t("care_actions.\(key)")).font(.body(13)).foregroundStyle(p.ivory.color)
                Spacer()
                Text("+\(model.rules.at("care_points.\(key)").i)").font(.body(12, .semibold)).monospacedDigit().foregroundStyle(p.sageInk)
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background(hover ? p.sage.color(0.08) : .clear, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(hover ? p.sage.color(0.4) : p.lineSoft, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.975))
        .disabled(busy)
        .onHover { hover = $0 }
        .writes(model)
    }
}

struct FocusSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let f = model.state["focus"]
        VStack(alignment: .leading, spacing: 10) {
            MiniRow(label: model.t("board.focus_today")) {
                Text(model.t("board.focus_value", ["used": Fmt.hours(f["today_minutes"].n), "limit": f["daily_limit_hours"]]))
            }
            Meter(value: f["today_minutes"].n / max(1, f["daily_limit_minutes"].n))
        }
        .padding(.vertical, 18)
    }
}

struct DeadlineMini: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let open = Array(model.state["deadlines"].list.filter { !$0["is_done"].on }.prefix(2))
        VStack(alignment: .leading, spacing: 10) {
            BoardLabel(text: model.t("nav.deadlines")) {
                Button(model.t("common.show_all")) { model.show(.deadlines) }.buttonStyle(.plain).font(.body(12.5)).foregroundStyle(p.faint.color)
            }
            ForEach(open, id: \.self["id"].str) { d in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(d["title"].str).font(.body(13.5, .medium)).foregroundStyle(p.ivory.color).lineLimit(1)
                        Spacer()
                        PaceChip(pace: d["pace"])
                    }
                    Text("\(daysLeftText(model, d.at("pace.days_remaining").i)). \(paceMessage(model, d["pace"]))").font(.body(12.5)).foregroundStyle(p.slate.color)
                }
            }
        }
        .padding(.vertical, 18)
    }
}

struct PaceChip: View {
    var pace: JSON
    @Environment(AppModel.self) private var model
    var body: some View {
        switch pace["status"].str {
        case "Ahead": Chip(tone: .good) { Image(systemName: "arrow.up.right"); Text(model.t("deadlines.ahead")) }
        case "Behind": Chip(tone: .warn) { Image(systemName: "arrow.down.right"); Text(model.t("deadlines.behind")) }
        case "Done": Chip(tone: .good) { Image(systemName: "checkmark"); Text(model.t("deadlines.done")) }
        default: Chip { Image(systemName: "arrow.right"); Text(model.t("deadlines.on_pace")) }
        }
    }
}

@MainActor func daysLeftText(_ model: AppModel, _ n: Int) -> String {
    if n == 0 { return model.t("deadlines.due_today") }
    if n < 0 { return model.t("deadlines.late", ["n": -n]) }
    return model.t("deadlines.days_left", ["n": n])
}
@MainActor func paceMessage(_ model: AppModel, _ pace: JSON) -> String {
    if pace["status"].str == "Done" { return model.t("deadlines.done") }
    let n = pace["matches_this_week"].i
    return n == 0 ? model.t("deadlines.week_done") : n == 1 ? model.t("deadlines.week_one") : model.t("deadlines.week_n", ["n": n])
}

struct LogSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let list = model.state["today_actions"].list
        VStack(alignment: .leading, spacing: 0) {
            BoardLabel(text: model.t("log.title")) {
                if list.count > 5 { Button(model.t("log.all", ["n": list.count])) { model.sheet = .log }.arenaButton(.ghost, .sm) }
                else { Kbd(key: "⌘Z") }
            }
            if list.isEmpty { Text(model.t("log.empty")).font(.body(12.5)).foregroundStyle(p.faint.color) }
            else { ActionLog(limit: 5) }
        }
        .padding(.vertical, 18)
    }
}

/// Today's actions, newest first, each with Undo or Redo.
struct ActionLog: View {
    var limit: Int
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let list = Array(model.state["today_actions"].list.prefix(limit))
        VStack(alignment: .leading, spacing: 2) {
            if list.isEmpty { Text(model.t("log.empty")).font(.body(13)).foregroundStyle(p.faint.color) }
            ForEach(list, id: \.self["id"].str) { a in
                let label = model.actionLabel(a)
                HStack(spacing: 10) {
                    Text(a["time"].str).font(.body(12)).monospacedDigit().foregroundStyle(p.faint.color).frame(width: 40, alignment: .leading)
                    Text(label).font(.body(13)).foregroundStyle(a["undone"].on ? p.faint.color : p.ivory.color)
                        .strikethrough(a["undone"].on, color: p.faint.color).lineLimit(2)
                    if a["device"].on && a["device"].str != "mac" { Chip(model.t("log.iphone")) }
                    Spacer(minLength: 6)
                    if a["undone"].on {
                        Button(model.t("common.redo")) { Task { await model.redo(a["id"].str) } }.arenaButton(.ghost, .sm).writes(model)
                    } else {
                        Button { Task { await model.undo(a["id"].str) } } label: { HStack(spacing: 4) { Image(systemName: "arrow.uturn.backward"); Text(model.t("common.undo")) } }
                            .arenaButton(.ghost, .sm).writes(model)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }
}

// MARK: - Layout helper

/// Wraps its children onto new lines (chips).
struct FlowRow: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing; rowH = max(rowH, s.height); maxX = max(maxX, x)
        }
        return CGSize(width: min(width, maxX), height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
    }
}

// MARK: - Shadow mode on write buttons

extension View {
    /// A button that writes: disabled in shadow mode, with the reason as its tip (plan section 9).
    func writes(_ model: AppModel) -> some View {
        modifier(WritesModifier(canWrite: model.canWrite, tip: model.t("mac.shadow_tip")))
    }
}

struct WritesModifier: ViewModifier {
    var canWrite: Bool
    var tip: String
    func body(content: Content) -> some View {
        if canWrite { content } else { content.disabled(true).help(tip) }
    }
}
