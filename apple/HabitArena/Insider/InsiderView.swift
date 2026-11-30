// The All-Being Insider page (November 30, 2026): an oracle frame around a tactical dossier, and the
// Big Idea Log. Not a chat: the Insider answers in fixed sections. The facts are the app's own
// count (ArenaCore Planning/Insider.swift); the on-device model (InsiderModel.swift) only names
// patterns and advises, and every item shows the facts it cites.

import ArenaCore
import SwiftUI

struct InsiderView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let tab = model.pageData["insider_tab"]?.string ?? "dossier"
        VStack(alignment: .leading, spacing: 0) {
            PageHead(title: model.t("insider.title"), sub: model.t("insider.subtitle", ["weeks": model.rules.at("insider.weeks").i])) {
                Segmented(options: [("dossier", model.t("insider.tab_dossier")), ("ideas", model.t("insider.tab_ideas"))],
                          selection: Binding(get: { tab }, set: { model.pageData["insider_tab"] = .string($0) }))
            }
            if tab == "ideas" { BigIdeaLog() } else { InsiderDossier() }
        }
    }
}

// MARK: - The dossier

struct InsiderDossier: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var consulting = false
    @State private var problem: String? = nil
    @State private var shown: String? = nil

    var body: some View {
        let sheet = model.pageData["insider_facts"] ?? .null
        let readings = (model.pageData["insider_readings"] ?? .null).list
        let reading = readings.first { $0["id"].str == shown } ?? readings.first
        let status = InsiderOracle.status
        let enough = sheet["enough"].on
        VStack(alignment: .leading, spacing: 0) {
            OracleFrame(sheet: sheet, reading: reading, status: status, consulting: consulting, problem: problem,
                        canConsult: status == .ready && enough && !consulting && model.canWrite) {
                Task { await consult(sheet) }
            }
            if let reading {
                DossierSections(reading: reading).padding(.top, 34)
                FactSheet(facts: reading["facts"], heat: reading["heat"], from: reading["from"].str, to: reading["to"].str).padding(.top, 38)
            } else if sheet.on {
                FactSheet(facts: sheet["facts"], heat: sheet["heat"], from: sheet["from"].str, to: sheet["to"].str).padding(.top, 34)
            }
            if readings.count > 1 {
                PastReadings(readings: readings, current: reading?["id"].str ?? "") { shown = $0 }.padding(.top, 38)
            }
        }
    }

    private func consult(_ sheet: JSON) async {
        problem = nil
        consulting = true
        defer { consulting = false }
        do {
            let out = try await InsiderOracle.read(sheet, t: { k, v in model.t(k, v) }, rules: model.rules)
            let body: JSON = ["facts": sheet["facts"], "heat": sheet["heat"], "from": sheet["from"], "to": sheet["to"],
                              "reading": out.reading, "dropped": .int(out.dropped)]
            if await model.post("/api/insider/save", body) != nil {
                shown = nil
                await model.reloadPageData()
            }
        } catch {
            NSLog("Insider reading failed: \(error)")
            problem = model.t("insider.errors.read")
        }
    }
}

/// The oracle's frame: the sigil, its line, the window it read, and Consult.
struct OracleFrame: View {
    var sheet: JSON
    var reading: JSON?
    var status: InsiderOracle.Status
    var consulting: Bool
    var problem: String?
    var canConsult: Bool
    var consult: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let weeks = model.rules.at("insider.weeks").i
        let line: String = {
            if consulting { return model.t("insider.consulting") }
            if status != .ready { return model.t("insider.status.\(status.rawValue)") }
            if !sheet["enough"].on, let note = sheet["facts"].list.first(where: { $0["code"].str == "not_enough" }) { return note["text"].str }
            if let reading { return reading.at("reading.oracle").str.isEmpty ? model.t("insider.oracle_default") : reading.at("reading.oracle").str }
            return model.t("insider.first_time", ["weeks": weeks])
        }()
        DecoFrame(tone: .strong, padding: EdgeInsets(top: 26, leading: 30, bottom: 24, trailing: 30)) {
            HStack(alignment: .center, spacing: 30) {
                OracleSigil(active: consulting, asleep: status != .ready).frame(width: 128, height: 128)
                VStack(alignment: .leading, spacing: 10) {
                    Text(model.t("insider.oracle_name")).font(.body(13, .semibold)).foregroundStyle(p.gold.color)
                    Text(line).font(.body(20, .medium)).foregroundStyle(status == .ready ? p.ivory.color : p.slate.color)
                        .fixedSize(horizontal: false, vertical: true)
                    if let reading {
                        HStack(spacing: 14) {
                            Text(model.t("insider.read_of", ["from": Fmt.shortDate(reading["from"].str), "to": Fmt.shortDate(reading["to"].str)]))
                            Text(model.t("insider.consulted", ["date": Fmt.longDate(reading["created_at"].str)]))
                            if reading["dropped"].i > 0 { Text(model.t("insider.dropped", ["n": reading["dropped"].i])) }
                        }
                        .font(.body(12.5)).foregroundStyle(p.faint.color)
                    }
                    HStack(spacing: 12) {
                        Button(action: consult) {
                            HStack(spacing: 7) {
                                Image(systemName: "eye")
                                Text(reading == nil ? model.t("insider.consult") : model.t("insider.consult_again"))
                            }
                        }
                        .arenaButton(.gold).disabled(!canConsult).writes(model)
                        if consulting { ProgressView().controlSize(.small) }
                        if let problem { Text(problem).font(.body(13)).foregroundStyle(p.amberInk) }
                    }
                    .padding(.top, 4)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// An astrolabe with an open eye, drawn in code. It turns slowly while the Insider reads.
struct OracleSigil: View {
    var active: Bool
    var asleep: Bool
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.snapshotting) private var snap

    var body: some View {
        if active && !reduce && !snap {
            TimelineView(.animation) { tl in sigil(tl.date.timeIntervalSinceReferenceDate) }
        } else {
            sigil(0)
        }
    }

    private func sigil(_ t: Double) -> some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2 - 2
            func circle(_ k: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r * k, y: c.y - r * k, width: 2 * r * k, height: 2 * r * k)) }
            let ink = asleep ? p.slate : p.gold
            ctx.fill(circle(1), with: .radialGradient(Gradient(colors: [p.gold.color(asleep ? 0.03 : 0.10), .clear]),
                                                       center: c, startRadius: 0, endRadius: r))
            ctx.stroke(circle(1), with: .color(ink.color(0.6)), lineWidth: 1)
            ctx.stroke(circle(0.8), with: .color(ink.color(0.3)), lineWidth: 1)
            for i in 0..<36 {
                let a = Double(i) / 36 * 2 * .pi + t * 0.12
                let long = i % 9 == 0
                var tick = Path()
                tick.move(to: CGPoint(x: c.x + cos(a) * r * 0.84, y: c.y + sin(a) * r * 0.84))
                tick.addLine(to: CGPoint(x: c.x + cos(a) * r * (long ? 0.98 : 0.91), y: c.y + sin(a) * r * (long ? 0.98 : 0.91)))
                ctx.stroke(tick, with: .color(ink.color(long ? 0.85 : 0.4)), lineWidth: long ? 1.4 : 1)
            }
            let w = r * 0.6, h = asleep ? r * 0.06 : r * 0.5
            var eye = Path()
            eye.move(to: CGPoint(x: c.x - w, y: c.y))
            eye.addQuadCurve(to: CGPoint(x: c.x + w, y: c.y), control: CGPoint(x: c.x, y: c.y - h))
            eye.addQuadCurve(to: CGPoint(x: c.x - w, y: c.y), control: CGPoint(x: c.x, y: c.y + h))
            ctx.stroke(eye, with: .color(ink.color(0.95)), lineWidth: 1.5)
            if !asleep {
                let glow = active ? 0.6 + 0.4 * sin(t * 2.4) : 0.85
                ctx.fill(circle(0.2), with: .color(p.goldHi.color(glow)))
                ctx.stroke(circle(0.27), with: .color(p.gold.color(0.7)), lineWidth: 1)
                ctx.fill(circle(0.07), with: .color(p.abyss.color))
            }
        }
    }
}

/// Threats, orders and peak windows; each shows the facts it cites, with the app's numbers.
struct DossierSections: View {
    var reading: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let facts = Dictionary(reading["facts"].list.map { ($0["id"].str, $0) }, uniquingKeysWith: { a, _ in a })
        let r = reading["reading"]
        HStack(alignment: .top, spacing: 40) {
            VStack(alignment: .leading, spacing: 0) {
                SectionHead(model.t("insider.threats"))
                if r["threats"].list.isEmpty { Text(model.t("insider.no_threats")).font(.body(14)).foregroundStyle(p.slate.color) }
                ForEach(Array(r["threats"].list.enumerated()), id: \.offset) { _, th in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.shield").foregroundStyle(p.amberInk)
                            Text(th["name"].str).font(.body(15, .semibold)).foregroundStyle(p.ivory.color)
                        }
                        if th["counter"].on { Text(th["counter"].str).font(.body(14)).foregroundStyle(p.ivory.color).fixedSize(horizontal: false, vertical: true) }
                        ForEach(th["facts"].list.map(\.str), id: \.self) { id in if let f = facts[id] { FactLine(fact: f) } }
                    }
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
                }
                SectionHead(model.t("insider.orders")).padding(.top, 34)
                if r["orders"].list.isEmpty { Text(model.t("insider.no_orders")).font(.body(14)).foregroundStyle(p.slate.color) }
                ForEach(Array(r["orders"].list.enumerated()), id: \.offset) { _, o in
                    OrderRow(order: o, fact: facts[o["fact"].str])
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                SectionHead(model.t("insider.peaks"))
                HeatGrid(heat: reading["heat"])
                if r["peaks"].list.isEmpty { Text(model.t("insider.no_peaks")).font(.body(14)).foregroundStyle(p.slate.color).padding(.top, 14) }
                ForEach(Array(r["peaks"].list.enumerated()), id: \.offset) { _, pk in
                    VStack(alignment: .leading, spacing: 6) {
                        if let f = facts[pk["fact"].str] { FactLine(fact: f, strong: true) }
                        if pk["use"].on { Text(pk["use"].str).font(.body(14)).foregroundStyle(p.ivory.color).fixedSize(horizontal: false, vertical: true) }
                    }
                    .padding(.top, 16)
                }
            }
            .frame(width: 430, alignment: .leading)
        }
    }
}

/// One fact: its id and the app's own words and numbers.
struct FactLine: View {
    var fact: JSON
    var strong = false
    @Environment(\.palette) private var p
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(fact["id"].str).font(.body(11.5, .semibold)).monospacedDigit().foregroundStyle(p.gold.color)
                .padding(.horizontal, 5).padding(.vertical, 1)
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(p.line, lineWidth: 1))
            Text(fact["text"].str).font(.body(strong ? 14 : 12.5)).foregroundStyle(strong ? p.ivory.color : p.slate.color)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// An order for the next 7 days, and a way to turn it into a quest.
struct OrderRow: View {
    var order: JSON
    var fact: JSON?
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap

    var body: some View {
        let champs = model.activeChampions
        let named = champs.first { $0["name"].str == order["champion"].str }
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "scope").foregroundStyle(p.gold.color).padding(.top, 2)
            VStack(alignment: .leading, spacing: 6) {
                Text(order["action"].str).font(.body(15, .semibold)).foregroundStyle(p.ivory.color).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if order["when"].on { Chip(order["when"].str, tone: .gold) }
                    Chip(named?["name"].str ?? model.t("insider.any_champion"))
                }
                if let fact { FactLine(fact: fact) }
            }
            Spacer(minLength: 8)
            if let named {
                Button(model.t("insider.make_quest")) { Task { await add(named) } }.arenaButton(.plain, .sm).writes(model)
            } else if snap || champs.isEmpty {
                Button(model.t("insider.make_quest")) {}.arenaButton(.plain, .sm).disabled(champs.isEmpty)
            } else {
                Menu(model.t("insider.make_quest")) {
                    ForEach(champs, id: \.self["id"].str) { c in Button(c["name"].str) { Task { await add(c) } } }
                }
                .menuStyle(.borderlessButton).fixedSize().writes(model)
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
    }

    private func add(_ c: JSON) async {
        if let r = await model.post("/api/tasks", ["title": order["action"], "champion_id": c["id"]]) {
            model.toast(model.t("insider.quest_made", ["title": order["action"].str, "name": c["name"].str]), undo: r["action"]["id"].string)
        }
    }
}

/// Focused minutes by weekday (rows, Monday first) and hour of the day (columns).
struct HeatGrid: View {
    var heat: JSON
    @Environment(\.palette) private var p
    var body: some View {
        let rows = heat.list.map { $0.list.map(\.i) }
        let top = max(1, rows.flatMap { $0 }.max() ?? 1)
        VStack(alignment: .leading, spacing: 4) {
            ForEach(0..<min(7, rows.count), id: \.self) { d in
                HStack(spacing: 2) {
                    Text(String(Fmt.weekdays[d].prefix(3))).font(.body(11)).foregroundStyle(p.faint.color).frame(width: 30, alignment: .leading)
                    ForEach(0..<min(24, rows[d].count), id: \.self) { h in
                        let v = Double(rows[d][h]) / Double(top)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(v > 0 ? p.gold.color(0.18 + 0.82 * v.squareRoot()) : p.ivory.color(0.05))
                            .frame(width: 14, height: 14)
                    }
                }
            }
            HStack(spacing: 0) {
                Spacer().frame(width: 32)
                ForEach([0, 6, 12, 18], id: \.self) { h in
                    Text(String(format: "%02d:00", h)).font(.body(10.5)).monospacedDigit().foregroundStyle(p.faint.color).frame(width: 16 * 6, alignment: .leading)
                }
            }
        }
    }
}

/// The whole count: what the Insider read, in the app's words.
struct FactSheet: View {
    var facts: JSON
    var heat: JSON
    var from: String
    var to: String
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: model.t("insider.facts_title")) {
                Text(model.t("insider.facts_sub", ["from": Fmt.shortDate(from), "to": Fmt.shortDate(to)])).font(.body(13)).foregroundStyle(p.slate.color)
            }
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(facts.list.enumerated()), id: \.offset) { _, f in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Dot(color: tone(f["tone"].str))
                        FactLine(fact: f)
                    }
                }
            }
        }
    }
    private func tone(_ t: String) -> Color {
        switch t { case "good": p.sage.color; case "watch": p.amber.color(0.5); case "threat": p.amber.color; default: p.slate.color }
    }
}

/// Earlier readings, newest first; one click shows it.
struct PastReadings: View {
    var readings: [JSON]
    var current: String
    var pick: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(model.t("insider.past"))
            ForEach(readings, id: \.self["id"].str) { r in
                Button { pick(r["id"].str) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        Text(Fmt.longDate(r["created_at"].str)).font(.body(13, .medium)).foregroundStyle(r["id"].str == current ? p.goldHi.color : p.ivory.color)
                            .frame(width: 130, alignment: .leading)
                        Text(r.at("reading.oracle").str).font(.body(13)).foregroundStyle(p.slate.color).lineLimit(1)
                        Spacer()
                    }
                    .padding(.vertical, 9).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
            }
        }
    }
}

// MARK: - The Big Idea Log

struct BigIdeaLog: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var title = ""
    @State private var why = ""
    @State private var someday: Date? = nil

    var body: some View {
        let ideas = (model.pageData["big_ideas"] ?? .null).list
        VStack(alignment: .leading, spacing: 0) {
            DecoFrame(tone: .quiet, padding: EdgeInsets(top: 20, leading: 22, bottom: 20, trailing: 22)) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(model.t("insider.ideas.capture_title")).font(.display(18)).foregroundStyle(p.ivory.color)
                    Text(model.t("insider.ideas.capture_hint")).font(.body(13.5)).foregroundStyle(p.slate.color)
                    ArenaField(placeholder: model.t("insider.ideas.title_placeholder"), text: $title, leaveOnEscape: true)
                    ArenaField(placeholder: model.t("insider.ideas.why_placeholder"), text: $why, leaveOnEscape: true)
                    HStack(spacing: 12) {
                        Text(model.t("insider.ideas.someday")).font(.body(13)).foregroundStyle(p.slate.color)
                        DateField(date: $someday, minimum: Date())
                        Spacer()
                        Button { Task { await add() } } label: { HStack { Image(systemName: "plus"); Text(model.t("insider.ideas.add")) } }
                            .arenaButton(.gold).disabled(title.trimmingCharacters(in: .whitespaces).isEmpty).writes(model)
                    }
                }
            }
            if ideas.isEmpty {
                Text(model.t("insider.ideas.empty")).font(.body(14)).foregroundStyle(p.slate.color).padding(.top, 28)
            } else {
                VStack(spacing: 18) {
                    ForEach(ideas, id: \.self["id"].str) { idea in IdeaCard(idea: idea) }
                }
                .padding(.top, 28)
            }
        }
    }

    private func add() async {
        var body: JSON = ["title": .string(title), "why": .string(why)]
        if let someday { body["someday"] = .string(isoDay(someday)) }
        if let r = await model.post("/api/ideas/add", body) {
            model.toast(model.t("insider.ideas.added", ["title": r.at("idea.title").str]), undo: r["action"]["id"].string)
            title = ""; why = ""; someday = nil
            await model.reloadPageData()
        }
    }
}

/// One Big Idea: why it matters, its quests, and the steps the Insider proposed.
struct IdeaCard: View {
    var idea: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var thinking = false
    @State private var problem: String? = nil
    @State private var unpicked: Set<Int> = []
    @State private var champion = ""

    var body: some View {
        let open = idea["status"].str == "open"
        let steps = idea["plan"].list
        let quests = idea["quests"].list
        let status = InsiderOracle.status
        DecoFrame(tone: open ? .quiet : .custom(p.lineSoft), padding: EdgeInsets(top: 20, leading: 22, bottom: 18, trailing: 22)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(idea["title"].str).font(.display(20)).foregroundStyle(open ? p.ivory.color : p.slate.color)
                    if idea["someday"].on { Chip(model.t("insider.ideas.by", ["date": Fmt.longDate(idea["someday"].str)]), tone: .gold) }
                    if !open { Chip(model.t("insider.ideas.status_\(idea["status"].str)")) }
                    Spacer()
                    if open {
                        Button(model.t("insider.ideas.done")) { Task { await setStatus("done") } }.arenaButton(.ghost, .sm).writes(model)
                        Button(model.t("insider.ideas.archive")) { Task { await setStatus("archived") } }.arenaButton(.ghost, .sm).writes(model)
                    } else {
                        Button(model.t("insider.ideas.reopen")) { Task { await setStatus("open") } }.arenaButton(.ghost, .sm).writes(model)
                    }
                }
                if idea["why"].on { Text(idea["why"].str).font(.body(14)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true) }
                if !quests.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(model.t("insider.ideas.quests", ["done": idea["quests_done"].i, "n": quests.count])).font(.body(13, .semibold)).foregroundStyle(p.slate.color)
                        ForEach(quests, id: \.self["id"].str) { q in
                            HStack(spacing: 8) {
                                Image(systemName: q["is_done"].on ? "checkmark.circle.fill" : "circle").foregroundStyle(q["is_done"].on ? p.gold.color : p.faint.color)
                                Text(q["title"].str).font(.body(13.5)).foregroundStyle(q["is_done"].on ? p.slate.color : p.ivory.color)
                                Text(q["champion"].str).font(.body(12.5)).foregroundStyle(p.faint.color)
                            }
                        }
                    }
                }
                if open && !steps.isEmpty { proposal(steps) }
                if open {
                    HStack(spacing: 10) {
                        Button { Task { await ask() } } label: {
                            HStack(spacing: 7) { Image(systemName: "eye"); Text(model.t(steps.isEmpty ? "insider.ideas.ask" : "insider.ideas.ask_again")) }
                        }
                        .arenaButton(.plain, .sm).disabled(status != .ready || thinking || !model.canWrite).writes(model)
                        if thinking {
                            ProgressView().controlSize(.small)
                            Text(model.t("insider.ideas.thinking")).font(.body(13)).foregroundStyle(p.slate.color)
                        } else if status != .ready {
                            Text(model.t("insider.status.\(status.rawValue)")).font(.body(12.5)).foregroundStyle(p.faint.color).lineLimit(2)
                        }
                        if let problem { Text(problem).font(.body(13)).foregroundStyle(p.amberInk) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func proposal(_ steps: [JSON]) -> some View {
        let champs = model.activeChampions
        let chosen = champs.first { $0["id"].str == champion } ?? champs.first
        let picked = steps.indices.filter { !unpicked.contains($0) }
        VStack(alignment: .leading, spacing: 10) {
            Text(model.t("insider.ideas.steps_title")).font(.body(13, .semibold)).foregroundStyle(p.gold.color)
            Text(model.t("insider.ideas.steps_hint")).font(.body(12.5)).foregroundStyle(p.faint.color)
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                Button {
                    if unpicked.contains(i) { unpicked.remove(i) } else { unpicked.insert(i) }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: unpicked.contains(i) ? "square" : "checkmark.square.fill").foregroundStyle(unpicked.contains(i) ? p.faint.color : p.gold.color)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(s["title"].str).font(.body(14, .medium)).foregroundStyle(p.ivory.color)
                                Chip(model.t("insider.ideas.sizes.\(s["size"].str)"))
                            }
                            if s["first_action"].on {
                                Text(model.t("insider.ideas.first_action", ["text": s["first_action"].str])).font(.body(12.5)).foregroundStyle(p.slate.color)
                            }
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if champs.isEmpty {
                Text(model.t("insider.ideas.no_champion")).font(.body(13)).foregroundStyle(p.amberInk)
            } else {
                HStack(alignment: .center, spacing: 8) {
                    Text(model.t("insider.ideas.champion")).font(.body(13)).foregroundStyle(p.slate.color)
                    ForEach(champs, id: \.self["id"].str) { c in
                        let on = c["id"].str == chosen?["id"].str
                        Button { champion = c["id"].str } label: {
                            Text(c["name"].str).font(.body(12.5, .medium))
                                .padding(.horizontal, 10).frame(height: 26)
                                .foregroundStyle(on ? p.goldHi.color : p.slate.color)
                                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(on ? p.gold.color : p.line, lineWidth: 1))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Button(model.t("insider.ideas.make_quests", ["n": picked.count])) {
                        Task { await accept(picked.map { steps[$0] }, chosen) }
                    }
                    .arenaButton(.gold, .sm).disabled(picked.isEmpty || chosen == nil).writes(model)
                }
            }
        }
        .padding(14)
        .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
    }

    private func setStatus(_ s: String) async {
        _ = await model.post("/api/ideas/update", ["id": idea["id"], "status": .string(s)])
        await model.reloadPageData()
    }

    private func ask() async {
        problem = nil
        thinking = true
        defer { thinking = false }
        do {
            let steps = try await InsiderOracle.plan(idea, t: { k, v in model.t(k, v) }, rules: model.rules)
            if steps.isEmpty { problem = model.t("insider.errors.plan"); return }
            if await model.post("/api/ideas/plan", ["id": idea["id"], "steps": .array(steps)]) != nil {
                unpicked = []
                await model.reloadPageData()
            }
        } catch {
            NSLog("Insider plan failed: \(error)")
            problem = model.t("insider.errors.plan")
        }
    }

    private func accept(_ steps: [JSON], _ c: JSON?) async {
        guard let c else { return }
        if let r = await model.post("/api/ideas/accept", ["id": idea["id"], "champion_id": c["id"], "steps": .array(steps)]) {
            model.toast(model.t("insider.ideas.made", ["n": r["tasks"].list.count, "name": c["name"].str]), undo: r["action"]["id"].string)
            unpicked = []
            await model.reloadPageData()
        }
    }
}
