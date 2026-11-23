// The weekly wellbeing check on screen (the engine: Planning/Wellbeing.swift).
//  - WellbeingPanel: the week's status, the four parts, the next steps, what went well, and
//    the recent weeks as dots (the Schedule page; the Weekly Checkup without the dots).
//  - CalmNoteView: at most one calm note a day on Today (AppModel.pickCalmNote).
//  - MoodCheck: five faces in the evening; one tap logs the day's mood.

import ArenaCore
import SwiftUI

@MainActor
enum WellbeingText {
    static let pillars = ["sleep", "load", "recovery", "mood"]

    static func symbol(_ pillar: String, code: String = "") -> String {
        if code == "support" { return "heart" }
        switch pillar {
        case "sleep": return "moon.zzz"
        case "load": return "gauge.with.dots.needle.50percent"
        case "recovery": return "leaf"
        default: return "face.smiling"
        }
    }

    /// The words' values: a date becomes its day's name.
    static func vars(_ s: JSON) -> [String: Any] {
        var v: [String: Any] = [:]
        for (k, x) in s["vars"].object?.pairs ?? [] { v[k] = x }
        if let d = s["vars"]["date"].string { v["day"] = Fmt.weekdayName(d) }
        return v
    }

    static func tip(_ model: AppModel, _ s: JSON) -> String { model.t("wellbeing.tip.\(s["code"].str)", vars(s)) }

    static func todo(_ model: AppModel, _ s: JSON) -> String {
        let code = s["code"].str
        if code == "no_rest" && s["vars"]["date"].string == nil { return model.t("wellbeing.do.no_rest_any", vars(s)) }
        if code == "short_night_ahead" && s["vars"]["bedtime"].string == nil { return model.t("wellbeing.do.short_night_ahead_plain", vars(s)) }
        return model.t("wellbeing.do.\(code)", vars(s))
    }

    static func line(_ model: AppModel, _ k: String, _ x: JSON) -> String {
        switch k {
        case "sleep": return model.t("wellbeing.line.sleep", ["short": x["short_nights"].i, "quick": x["quick_returns"].i])
        case "load":
            return x["usual"].on ? model.t("wellbeing.line.load", ["hours": x["hours"].n, "usual": x["usual"].n])
                : model.t("wellbeing.line.load_new", ["hours": x["hours"].n])
        case "recovery": return model.t("wellbeing.line.recovery", ["rest": x["rest_days"].i, "breaks": x["breaks"].i, "wins": x["wins"].i])
        default:
            if x["logged"].i > 0 { return model.t("wellbeing.line.mood", ["avg": x["average"].n, "n": x["logged"].i]) }
            if x["energy_all"].i > 0 { return model.t("wellbeing.line.mood_energy", ["n": x["energy_low"].i, "m": x["energy_all"].i]) }
            return model.t("wellbeing.line.mood_none")
        }
    }
}

/// The level of a part (or of the week): sage for good, amber for watch and strained (never red).
struct LevelChip: View {
    var level: Int?
    @Environment(AppModel.self) private var model
    var body: some View {
        if let level {
            Chip(model.t("wellbeing.level.\(level)"), tone: level == 0 ? .good : .warn)
        } else {
            Chip(model.t("wellbeing.level.none"))
        }
    }
}

struct WellbeingPanel: View {
    var w: JSON
    /// The Weekly Checkup: its own title, no recent weeks.
    var checkup = false
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let status = w["status"].str
        let tips = Array(w["suggestions"].list.prefix(3))
        let good = w["good"].list
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: status == "healthy" ? "checkmark.seal" : status == "strained" ? "exclamationmark.circle" : "info.circle")
                    .font(.system(size: 17)).foregroundStyle(status == "healthy" ? p.sage.color : p.amber.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(checkup ? model.t("wellbeing.checkup_title") : model.t("wellbeing.week_title"))
                        .font(.body(12, .medium)).foregroundStyle(p.slate.color)
                    Text(model.t("wellbeing.status.\(status)")).font(.body(16, .semibold)).foregroundStyle(p.ivory.color)
                }
                Spacer(minLength: 8)
                if !checkup { history }
            }
            if ["healthy", "watch", "strained"].contains(status) {
                Text(model.t("wellbeing.status_body.\(status)")).font(.body(13)).foregroundStyle(p.slate.color)
            }
            HStack(alignment: .top, spacing: 8) {
                ForEach(WellbeingText.pillars, id: \.self) { k in pillar(k, w["pillars"][k]) }
            }
            if tips.isEmpty {
                Text(model.t("wellbeing.nothing_to_do")).font(.body(13)).foregroundStyle(p.sage.color)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(!tips.contains { $0["level"].i >= 1 } ? model.t("wellbeing.small_steps")
                         : checkup ? model.t("wellbeing.checkup_next") : model.t("wellbeing.next_steps"))
                        .font(.body(12.5, .semibold)).foregroundStyle(p.gold.color)
                    ForEach(Array(tips.enumerated()), id: \.offset) { _, s in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: WellbeingText.symbol(s["pillar"].str, code: s["code"].str)).font(.system(size: 12))
                                .foregroundStyle(s["level"].i >= 2 ? p.amber.color : p.slate.color).frame(width: 16).padding(.top, 2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(WellbeingText.tip(model, s)).font(.body(13.5, .medium)).foregroundStyle(p.ivory.color)
                                Text(WellbeingText.todo(model, s)).font(.body(13)).foregroundStyle(p.slate.color)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            if !good.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(model.t("wellbeing.going_well")).font(.body(12.5, .semibold)).foregroundStyle(p.sage.color)
                    Text(good.map { model.t("wellbeing.good.\($0.str)") }.joined(separator: " ")).font(.body(12.5)).foregroundStyle(p.slate.color)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text(model.t("wellbeing.about")).font(.body(11.5)).foregroundStyle(p.faint.color)
        }
        .padding(16)
        .background(p.lacquer.color(0.7), in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.line, lineWidth: 1))
    }

    private func pillar(_ k: String, _ x: JSON) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: WellbeingText.symbol(k)).font(.system(size: 12)).foregroundStyle(p.slate.color)
                Text(model.t("wellbeing.pillar.\(k)")).font(.body(13, .semibold)).foregroundStyle(p.ivory.color)
            }
            LevelChip(level: x["level"].int)
            Text(WellbeingText.line(model, k, x)).font(.body(12)).foregroundStyle(p.slate.color)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(10)
        .background(p.well.color(0.55), in: RoundedRectangle(cornerRadius: 3))
    }

    /// The recent weeks as dots: sage healthy, amber watch, filled amber strained, hollow without data.
    private var history: some View {
        let weeks = w["history"].list
        return HStack(spacing: 5) {
            Text(model.t("wellbeing.history")).font(.body(11.5)).foregroundStyle(p.faint.color).padding(.trailing, 3)
            ForEach(Array(weeks.enumerated()), id: \.offset) { _, h in
                let st = h["status"].str
                let color = st == "healthy" ? p.sage.color : st == "none" ? p.faint.color : p.amber.color
                ZStack {
                    if st == "none" { Circle().strokeBorder(color, lineWidth: 1) }
                    else { Circle().fill(color.opacity(st == "watch" ? 0.55 : 1)) }
                    if h["current"].on { Circle().strokeBorder(p.goldHi.color, lineWidth: 1.5).padding(-3) }
                }
                .frame(width: 9, height: 9)
                .help(model.t("wellbeing.history_week", ["date": Fmt.shortDate(h["week_start"].str), "status": model.t("wellbeing.status.\(st)"),
                                                          "hours": h["hours"].n]))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(weeks.map { model.t("wellbeing.history_week", ["date": Fmt.shortDate($0["week_start"].str), "status": model.t("wellbeing.status.\($0["status"].str)"), "hours": $0["hours"].n]) }.joined(separator: ". "))
    }
}

/// The calm note on Today: one a day at most (AppModel.pickCalmNote). Not today sets it aside.
struct CalmNoteView: View {
    var note: JSON
    @Environment(AppModel.self) private var model

    var body: some View {
        let code = note["code"].str
        Notice(tone: code == "support" ? .lore : .sage, symbol: WellbeingText.symbol(note["pillar"].str, code: code),
               title: WellbeingText.tip(model, note), bodyText: WellbeingText.todo(model, note)) {
            HStack(spacing: 8) {
                if code == "no_rest", let d = note["vars"]["date"].string {
                    Button(model.t("wellbeing.rest_on", ["day": Fmt.weekdayName(d)])) { Task { await restOn(d) } }
                        .arenaButton(.plain, .sm).writes(model)
                } else if code != "support" {
                    Button(model.t("wellbeing.card_open")) { model.show(.schedule) }.arenaButton(.plain, .sm)
                }
                Button(code == "support" ? model.t("wellbeing.card_thanks") : model.t("wellbeing.card_dismiss")) { model.dismissCalmNote() }
                    .arenaButton(.ghost, .sm)
            }
        }
    }

    private func restOn(_ date: String) async {
        if let r = await model.post("/api/rest-day/set", ["date": .string(date)]) {
            model.toast(model.t("schedule.rest_pick.done_set", ["day": Fmt.weekdayName(date)]), undo: r["action"]["id"].string)
            model.dismissCalmNote()
        }
    }
}

/// A face for a mood from 1 (very low) to 5 (great): the mouth bends with the value.
struct MoodFace: View {
    var value: Int
    var selected = false
    var size: CGFloat = 26
    @Environment(\.palette) private var p

    var body: some View {
        let ink = selected ? p.goldHi.color : p.slate.color
        Canvas { g, sz in
            let r = min(sz.width, sz.height) / 2 - 1.5
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            let face = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
            if selected { g.fill(face, with: .color(p.gold.color(0.22))) }
            g.stroke(face, with: .color(ink), lineWidth: 1.4)
            for dx in [-0.36, 0.36] {
                let e = CGPoint(x: c.x + r * dx, y: c.y - r * 0.2)
                g.fill(Path(ellipseIn: CGRect(x: e.x - r * 0.1, y: e.y - r * 0.1, width: r * 0.2, height: r * 0.2)), with: .color(ink))
            }
            let bend = CGFloat(value - 3) / 2          // -1 a frown, 0 flat, 1 a smile
            let y = c.y + r * 0.36 - bend * r * 0.08
            var mouth = Path()
            mouth.move(to: CGPoint(x: c.x - r * 0.42, y: y))
            mouth.addQuadCurve(to: CGPoint(x: c.x + r * 0.42, y: y), control: CGPoint(x: c.x, y: y + bend * r * 0.42))
            g.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }
        .frame(width: size, height: size)
    }
}

/// The evening mood check: five faces, one tap. It shows from 17:00 until the day ends
/// (04:00); a tap on another face changes the day's mood.
struct MoodCheck: View {
    /// Snapshots show it at any hour.
    var always = false
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let s = model.state
        let hour = Int(s.at("now.local").str.dropFirst(11).prefix(2)) ?? 12
        if always || !(hour < 17 && hour >= 4) {
            let current = s["mood_today"].int
            HStack(spacing: 14) {
                Image(systemName: "face.smiling").font(.system(size: 19)).foregroundStyle(p.gold.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.t("wellbeing.mood_prompt")).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                    if let current {
                        Text(model.t("wellbeing.mood_names.\(current)")).font(.body(12.5)).foregroundStyle(p.faint.color)
                    }
                }
                Spacer(minLength: 8)
                HStack(spacing: 8) {
                    ForEach(1...5, id: \.self) { v in
                        Button { Task { await log(v) } } label: { MoodFace(value: v, selected: current == v) }
                            .buttonStyle(PressStyle(depth: 0.9))
                            .help(model.t("wellbeing.mood_names.\(v)"))
                            .accessibilityLabel(model.t("wellbeing.mood_names.\(v)"))
                            .accessibilityAddTraits(current == v ? .isSelected : [])
                            .writes(model)
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .background(p.lacquer.color(0.7), in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.line, lineWidth: 1))
            .padding(.top, 12)
        }
    }

    private func log(_ v: Int) async {
        if let r = await model.post("/api/mood", ["value": .int(v)]) {
            model.toast(model.t("wellbeing.mood_saved"), undo: r["action"]["id"].string)
        }
    }
}
