// Deadlines (static/js/views/deadlines.js): pace against a plan line, the capacity check,
// Clash, two weeks of Busy days, and the finished list.

import ArenaCore
import SwiftUI

struct DeadlinesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    /// The forecast and the what-if check (DeadlinePlan.swift), again whenever deadlines,
    /// Busy days, shifts or the day change.
    @State private var plan: JSON = .null

    /// Snapshots pass the plan (their views never run tasks).
    init(plan: JSON = .null) { _plan = State(initialValue: plan) }

    var body: some View {
        let s = model.state
        let open = s["deadlines"].list.filter { !$0["is_done"].on }
        let done = s["deadlines"].list.filter { $0["is_done"].on }
        VStack(alignment: .leading, spacing: 0) {
            PageHead(title: model.t("deadlines.title"), sub: model.t("deadlines.subtitle")) {
                Button { model.sheet = .deadline(id: nil) } label: { HStack { Image(systemName: "plus"); Text(model.t("deadlines.add")) } }
                    .arenaButton(.gold).writes(model)
            }
            clashNotice(s)
            CapacityLine()
                .padding(.bottom, 22)
            if open.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "hourglass").font(.system(size: 26, weight: .light)).foregroundStyle(p.gold.color)
                    Text(model.t("deadlines.empty")).font(.display(18)).foregroundStyle(p.ivory.color)
                }
                .padding(.vertical, 26)
            } else {
                VStack(spacing: 18) {
                    ForEach(open, id: \.self["id"].str) { d in
                        DeadlineCard(d: d, forecast: plan["deadlines"].list.first { $0["id"].str == d["id"].str })
                    }
                }
            }
            if plan["days"].on { RestWhatIfStrip(plan: plan).padding(.top, 36) }
            BusyStrip().padding(.top, 36)
            if !done.isEmpty {
                SectionHead(model.t("deadlines.done")).padding(.top, 36)
                VStack(spacing: 0) {
                    ForEach(done, id: \.self["id"].str) { d in
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(p.gold.color)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d["title"].str).font(.body(14, .medium)).foregroundStyle(p.ivory.color)
                                HStack(spacing: 12) { Text(d["champion_name"].str); Text(Fmt.shortDate(d["due_date"].str)) }
                                    .font(.body(12.5)).foregroundStyle(p.slate.color)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
                    }
                }
            }
        }
        .task(id: DeadlinePlanKey(deadlines: s["deadlines"], busy: s["busy_days"], shifts: s["schedule"], day: model.today)) {
            plan = (try? await model.engine?.deadlinePlan()) ?? .null
        }
    }

    @ViewBuilder private func clashNotice(_ s: JSON) -> some View {
        let clash = s["clash"]
        if clash.on {
            Notice(tone: .hex, symbol: "bolt.shield", title: model.t("clash.active", ["name": clash["deadline_title"].str]),
                   bodyText: model.t("clash.active_body", ["days": max(0, clash["days_left"].i)])) {
                Button(model.t("clash.victory")) { Task { await finishClash(clash["id"], win: true) } }.arenaButton(.gold, .sm).writes(model)
                Button(model.t("clash.late")) { Task { await finishClash(clash["id"], win: false) } }.arenaButton(.plain, .sm).writes(model)
            }
            .padding(.bottom, 22)
        } else if s.at("recovery.active").on {
            Notice(tone: .sage, symbol: "leaf", title: model.t("clash.recovery", ["date": Fmt.shortDate(s.at("recovery.end").str)]))
                .padding(.bottom, 22)
        }
    }

    private func finishClash(_ id: JSON, win: Bool) async {
        guard let r = await model.post("/api/clash/finish", ["clash_id": id, "is_victorious": .bool(win)]) else { return }
        Sound.chime(win ? .promo : .care, model.state)
        let lp = r["bonus_lp"].on ? r["bonus_lp"].i : (model.rules.at("clash.victory_bonus_lp").int ?? 50)
        model.toast(win ? model.t("clash.victory_toast", ["lp": lp]) : model.t("clash.late_toast"), undo: r["action"]["id"].string)
    }
}

/// The capacity line: planned matches this week against what you said fits.
struct CapacityLine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let s = model.state
        let goals = s["champions"].list.filter { !$0["is_vitality"].on && !$0["is_benched"].on && $0["mode"].str != "normal" && !$0["is_frozen"].on }
            .reduce(0) { $0 + ($1["effective_weekly_goal"].on ? $1["effective_weekly_goal"].i : $1["weekly_goal"].i) }
        let pace = s["deadlines"].list.filter { !$0["is_done"].on }.reduce(0) { $0 + $1.at("pace.matches_this_week").i }
        let planned = goals + pace
        let capacity = Int(s.at("settings.capacity").n)
        if capacity > 0 {
            let over = planned > capacity
            HStack(spacing: 12) {
                Image(systemName: over ? "info.circle" : "checkmark").foregroundStyle(over ? p.amber.color : p.sage.color)
                Text.join(Text("\(model.t("deadlines.capacity")): ").fontWeight(.semibold), Text(over ? model.t("deadlines.capacity_over", ["planned": planned, "capacity": capacity]) : model.t("deadlines.capacity_line", ["planned": planned, "capacity": capacity])))
                    .font(.body(13.5)).foregroundStyle(p.ivory.color)
                Spacer()
                Meter(value: Double(planned) / Double(capacity), color: over ? p.amber.color : p.sage.color).frame(width: 120)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(p.lacquer.color(0.7), in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(over ? p.amber.color(0.4) : p.line, lineWidth: 1))
        }
    }
}

/// paceBar() in components.js: progress, and a tick where the plan line says you should be.
struct PaceBar: View {
    var d: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let pr = min(1, d.at("pace.progress").n)
        let ex = min(1, d.at("pace.expected_progress").n)
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(p.track.color)
                Capsule().fill(LinearGradient(colors: [p.goldLo.color, p.gold.color], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, pr * g.size.width))
                    .animation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.6), value: pr)
                Rectangle().fill(p.ivory.color(0.85)).frame(width: 2, height: 14)
                    .offset(x: max(0, ex * g.size.width - 1))
                    .help(model.t("deadlines.plan_today", ["n": d.at("pace.expected_by_today")]))
            }
        }
        .frame(height: 14)
        .accessibilityLabel(model.t("deadlines.progress", ["done": d["matches_done"].i, "total": d["estimate_matches"].i]))
    }
}

struct DeadlineCard: View {
    var d: JSON
    /// This deadline's forecast (DeadlinePlan.swift), when the plan has loaded.
    var forecast: JSON? = nil
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var writingSteps = false
    var body: some View {
        let s = model.state
        let pace = d["pace"]
        let c = model.champion(d["champion_id"].str)
        let clashBtn = !s["clash"].on && d.at("clash.eligible").on
        DecoFrame(tone: pace["status"].str == "Behind" ? .custom(p.amber.color(0.45)) : .strong) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            InlineEdit(value: d["title"].str, placeholder: model.t("deadlines.name_hint"), font: .display(20), color: p.ivory.color) { t in
                                if !t.isEmpty { await update(["title": .string(t)]) }
                            }
                            PaceChip(pace: pace)
                            if d.at("clash.suggested").on && !s["clash"].on { Chip(model.t("clash.suggest"), tone: .warn) }
                        }
                        HStack(spacing: 14) {
                            if let c { HStack(spacing: 6) { Dot(color: Color(hex: c["color"].str)); Text(c["name"].str) } }
                            DueDateButton(d: d)
                            Text(daysLeftText(model, pace["days_remaining"].i)).foregroundStyle(pace["days_remaining"].i <= 2 ? p.goldHi.color : p.slate.color)
                        }
                        .font(.body(13)).foregroundStyle(p.slate.color)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(d["matches_done"].i)").font(.body(30, .semibold)).monospacedDigit().foregroundStyle(p.ivory.color)
                            Text("/ \(d["estimate_matches"].i)").font(.body(15)).foregroundStyle(p.faint.color)
                        }
                        Text(model.t("common.matches")).font(.body(12)).foregroundStyle(p.faint.color)
                        // Change the estimate in place: one match less or more.
                        HStack(spacing: 4) {
                            Button { Task { await update(["estimate_matches": .int(max(1, d["estimate_matches"].i - 1))]) } } label: { Image(systemName: "minus") }
                                .arenaButton(.ghost, .sm).disabled(d["estimate_matches"].i <= 1).help(model.t("deadlines.estimate_less"))
                                .accessibilityLabel(model.t("deadlines.estimate_less")).writes(model)
                            Button { Task { await update(["estimate_matches": .int(d["estimate_matches"].i + 1)]) } } label: { Image(systemName: "plus") }
                                .arenaButton(.ghost, .sm).help(model.t("deadlines.estimate_more"))
                                .accessibilityLabel(model.t("deadlines.estimate_more")).writes(model)
                        }
                        .padding(.top, 4)
                    }
                }
                PaceBar(d: d).padding(.top, 16)
                HStack {
                    Text(paceMessage(model, pace))
                    Spacer()
                    Text(model.t("deadlines.plan_done", ["date": Fmt.shortDate(pace["plan_end"].str)]))
                }
                .font(.body(12.5)).foregroundStyle(p.slate.color).padding(.top, 8)
                if let forecast { ForecastLine(f: forecast).padding(.top, 8) }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "shoeprints.fill").font(.system(size: 12)).foregroundStyle(p.gold.color)
                    Text("\(model.t("deadlines.next_action")):").font(.body(13.5, .semibold)).foregroundStyle(p.ivory.color)
                    InlineEdit(value: d["next_action"].str, placeholder: model.t("deadlines.next_add"), font: .body(13.5), color: p.ivory.color) { t in
                        await update(["next_action": .string(t)])
                    }
                }
                .padding(.top, 12)
                StepsBox(d: d, writing: $writingSteps).padding(.top, d["step_quests"].list.isEmpty && !writingSteps ? 0 : 12)
                HStack(spacing: 10) {
                    Button { model.startMatch(champion: d["champion_id"].str, deadline: d["id"].str) } label: { HStack { Image(systemName: "play.fill"); Text(model.t("deadlines.start")) } }
                        .arenaButton(.gold, .sm).writes(model)
                    Button {
                        Task {
                            if let r = await model.post("/api/deadlines/complete", ["id": d["id"]]) {
                                Sound.chime(.mark, model.state)
                                model.toast(model.t("deadlines.completed"), undo: r["action"]["id"].string)
                            }
                        }
                    } label: { HStack { Image(systemName: "checkmark"); Text(model.t("deadlines.complete")) } }
                        .arenaButton(.plain, .sm).writes(model)
                    if !writingSteps {
                        Button { writingSteps = true } label: { HStack { Image(systemName: "list.bullet.indent"); Text(model.t("deadlines.steps.split")) } }
                            .arenaButton(.ghost, .sm).writes(model)
                    }
                    if clashBtn {
                        Button { startClash() } label: { HStack { Image(systemName: "bolt.shield"); Text(model.t("clash.start")) } }
                            .arenaButton(.hex, .sm).help(model.t("clash.what")).writes(model)
                    }
                    Spacer(minLength: 0)
                    IconButton(symbol: "square.and.pencil", label: model.t("common.edit")) { model.sheet = .deadline(id: d["id"].str) }
                }
                .padding(.top, 16)
            }
        }
    }

    /// Saves one change to the deadline (edit in place); the pace and the forecast follow.
    private func update(_ fields: JSON) async {
        var body = fields
        body["id"] = d["id"]
        if let r = await model.post("/api/deadlines/update", body) {
            model.toast(model.t("deadlines.updated"), undo: r["action"]["id"].string)
        }
    }

    private func startClash() {
        let days = model.rules.at("clash.max_days").int ?? 14
        let id = d["id"], champ = d["champion_id"]
        model.confirm(title: model.t("clash.confirm_title", ["name": d["title"].str]), body: model.t("clash.confirm_body", ["days": days]), confirm: model.t("clash.start")) {
            if await model.post("/api/clash/start", ["deadline_id": id, "champion_id": champ]) != nil {
                Sound.chime(.promo, model.state)
            }
        }
    }
}

/// Two weeks of days; click one to mark it Busy (with a reason) or clear it.
struct BusyStrip: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let s = model.state
        let today = model.today
        var detail: [String: String] = [:]
        for b in s["busy_days_detail"].list { detail[b["date"].str] = b["reason"].str }
        let busy = Set(s["busy_days"].list.map(\.str))
        return VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: model.t("deadlines.busy_title")) {
                Text(model.t("deadlines.busy_hint")).font(.body(13)).foregroundStyle(p.slate.color)
            }
            HStack(spacing: 6) {
                ForEach(0..<14, id: \.self) { i in
                    let day = Fmt.addDays(today, i)
                    let on = busy.contains(day)
                    let wd = Fmt.weekdayName(day)
                    let weekend = wd == "Saturday" || wd == "Sunday"
                    Button {
                        if on {
                            Task {
                                if let r = await model.post("/api/busy-days/toggle", ["date": .string(day)]) {
                                    model.toast(model.t("deadlines.busy_removed"), undo: r["action"]["id"].string)
                                }
                            }
                        } else {
                            model.sheet = .busy(date: day)
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Text(wd.prefix(3)).font(.body(11, .medium)).foregroundStyle(on ? p.amberInk : weekend ? p.faint.color : p.slate.color)
                            Text("\(Int(day.suffix(2)) ?? 0)").font(.body(16, .semibold)).monospacedDigit()
                                .foregroundStyle(on ? p.amberInk : day == today ? p.goldHi.color : p.ivory.color)
                            Text(on ? String(model.busyReason(detail[day] ?? "").prefix(11)) : " ").font(.body(9.5)).lineLimit(1)
                                .foregroundStyle(p.amberInk)
                        }
                        .frame(maxWidth: .infinity).frame(height: 66)
                        .background(on ? p.amber.color(0.14) : p.lacquer.color(0.6), in: RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(on ? p.amber.color(0.5) : day == today ? p.lineStrong : p.lineSoft, lineWidth: 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle(depth: 0.95))
                    .help(on ? "\(Fmt.shortDate(day)): \(model.busyReason(detail[day] ?? ""))" : Fmt.shortDate(day))
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .writes(model)
                }
            }
        }
    }
}
