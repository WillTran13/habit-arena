// Stats (static/js/views/stats.js): compared only with your own past. Period and Champion
// filters in one row, four tiles, then the charts, each with a table view.

import ArenaCore
import SwiftUI

let STAT_PERIODS = ["week", "month", "season", "year", "all_time"]

struct StatsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    @State var tables: Set<String> = []

    var body: some View {
        let st = model.pageData["stats"] ?? .null
        VStack(alignment: .leading, spacing: 0) {
            PageHead(title: model.t("stats.title"), sub: model.t("stats.subtitle"))
            filters.padding(.bottom, 26)
            if !st.on {
                ProgressView()
            } else {
                tiles(st)
                if st["total_matches"].i == 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: "chart.bar.xaxis").font(.system(size: 26, weight: .light)).foregroundStyle(p.gold.color)
                        Text(model.t("stats.empty")).font(.display(18)).foregroundStyle(p.ivory.color)
                    }
                    .padding(.top, 30)
                } else {
                    charts(st)
                }
            }
        }
        .task { await model.reloadPageData() }
    }

    private var filters: some View {
        let period = model.pageData["stats_period"]?.string ?? "season"
        let champs = model.state["champions"].list.filter { !$0["is_vitality"].on }
        let periods = model.words.value("stats.periods")
        let pick = Binding<String>(get: { period }, set: { v in model.pageData["stats_period"] = .string(v); Task { await model.reloadPageData() } })
        let champ = Binding<String>(get: { model.pageData["stats_champion"]?.string ?? "" },
                                    set: { v in model.pageData["stats_champion"] = v.isEmpty ? .null : .string(v); Task { await model.reloadPageData() } })
        return HStack(spacing: 14) {
            Segmented(options: STAT_PERIODS.map { ($0, periods[$0].string ?? $0) }, selection: pick)
            if snap {
                SnapField(text: champs.first { $0["id"].str == champ.wrappedValue }?["name"].str ?? model.t("stats.all_champions"), width: 220, chevron: true)
            } else {
                Picker("", selection: champ) {
                    Text(model.t("stats.all_champions")).tag("")
                    ForEach(champs, id: \.self["id"].str) { c in Text(c["name"].str).tag(c["id"].str) }
                }
                .labelsHidden().frame(width: 220)
            }
            Spacer()
        }
    }

    private func tiles(_ st: JSON) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(model.t("stats.focus_hours")).font(.body(12.5, .medium)).foregroundStyle(p.slate.color)
                Text(st["total_focus_hours"].str).font(.display(46, bold: true)).monospacedDigit().foregroundStyle(p.goldHi.color)
                Text(model.t("stats.tile_matches", ["n": st["wins_count"].i])).font(.body(12.5)).foregroundStyle(p.faint.color)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            tile(model.t("stats.ship_rate"), "\(Int(st["ship_rate"].n.rounded()))%", model.t("stats.tile_shipped", ["n": st["shipped_count"].i]))
            tile(model.t("stats.prime_rate"), "\(Int(st["prime_time_hit_rate"].n.rounded()))%", model.t("stats.tile_prime"))
            tile(model.t("stats.balance"), "\(Int(st["cp_percent"].n.rounded()))%", "\(st["total_lp"].i) LP · \(st["total_cp"].i) CP")
        }
        .padding(.vertical, 20).padding(.horizontal, 22)
        .background(p.lacquer.color(0.6), in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.line, lineWidth: 1))
    }

    private func tile(_ label: String, _ value: String, _ sub: String) -> some View {
        HStack(spacing: 0) {
            Rectangle().fill(p.lineSoft).frame(width: 1).padding(.trailing, 22)
            StatBlock(label: label, value: value, sub: sub)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func card<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) { c() }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.lacquer.color(0.45), in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.lineSoft, lineWidth: 1))
            .padding(.top, 18)
    }

    @ViewBuilder private func charts(_ st: JSON) -> some View {
        let s = model.state
        let weekly = st["weekly_bars"].list
        let weekdays = model.words.value("stats.weekdays").arrayValue.map(\.str)
        let hh = { (h: Int) in String(format: "%02d", h) }
        let minWord = model.t("common.min")
        let weekOf = model.t("stats.week_of", ["date": ""]).trimmingCharacters(in: .whitespaces)
        card {
            ChartHead(title: model.t("stats.weekly_bars"), tableID: "weekly", tables: $tables)
            if tables.contains("weekly") {
                DataTable(headers: [weekOf, model.t("stats.focus_hours")], rows: weekly.map { [$0["label"].str, $0["hours"].str] })
            } else {
                BarsChart(data: weekly.enumerated().map { i, b in
                    BarDatum(id: i, label: b["label"].str, value: b["hours"].n, highlight: i == weekly.count - 1,
                             tip: "\(model.t("stats.week_of", ["date": b["label"].str])): \(b["hours"].str) h")
                }, height: 190)
            }
        }
        card {
            ChartHead(title: model.t("stats.heatmap"), sub: model.t("stats.heatmap_note"), tables: $tables)
            Heatmap(cells: st["calendar_heatmap"], cell: 15, labels: true)
        }
        lpLines(st)
        HStack(alignment: .top, spacing: 18) {
            card {
                ChartHead(title: model.t("stats.tod"), sub: model.t("stats.tod_note"), tableID: "tod", tables: $tables)
                let tod = st["time_of_day"].list
                if tables.contains("tod") {
                    DataTable(headers: [model.t("stats.tod"), minWord], rows: tod.enumerated().filter { $0.element.n > 0 }.map { ["\(hh($0.offset)):00", $0.element.str] })
                } else {
                    BarsChart(data: tod.enumerated().map { h, v in
                        BarDatum(id: h, label: h % 3 == 0 ? hh(h) : "", value: v.n, tip: "\(hh(h)):00–\(hh((h + 1) % 24)):00: \(v.str) \(minWord)")
                    })
                }
            }
            card {
                ChartHead(title: model.t("stats.weekday"), sub: model.t("stats.weekday_note"), tableID: "wd", tables: $tables)
                let wd = st["weekday_minutes"].list
                if tables.contains("wd") {
                    DataTable(headers: [model.t("stats.weekday"), minWord], rows: wd.enumerated().map { [$0.offset < weekdays.count ? weekdays[$0.offset] : String($0.offset), $0.element.str] })
                } else {
                    BarsChart(data: wd.enumerated().map { i, v in
                        let name = i < weekdays.count ? weekdays[i] : ""
                        return BarDatum(id: i, label: String(name.prefix(3)), value: v.n, tip: "\(name): \(v.str) \(minWord)")
                    })
                }
            }
        }
        HStack(alignment: .top, spacing: 18) {
            card {
                ChartHead(title: model.t("stats.outcomes"), tables: $tables)
                SplitBar(parts: [
                    SplitPart(label: model.t("outcomes.shipped"), value: st["shipped_count"].n, color: p.goldHi.color),
                    SplitPart(label: model.t("outcomes.progress"), value: st["progress_count"].n, color: p.gold.color),
                    SplitPart(label: model.t("outcomes.stuck"), value: st["stuck_count"].n, color: p.placeholder.color),
                ])
                ChartHead(title: model.t("stats.blockers"), tables: $tables).padding(.top, 12)
                let blockers = st["top_blockers"].list
                if blockers.isEmpty {
                    Text(model.t("stats.no_blockers")).font(.body(13.5)).foregroundStyle(p.slate.color)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(blockers.enumerated()), id: \.offset) { i, b in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text("\(i + 1)").font(.body(12, .semibold)).monospacedDigit().foregroundStyle(p.gold.color).frame(width: 16)
                                Text(b.str).font(.body(13.5)).foregroundStyle(p.ivory.color)
                            }
                        }
                    }
                }
            }
            card {
                let target = s.at("balance.target_cp_percent").i, minP = s.at("balance.balanced_min_percent").i
                ChartHead(title: model.t("stats.balance_line"), sub: model.t("board.balance_target", ["target": target, "min": minP]), tableID: "bal", tables: $tables)
                let bal = st["balance_line"].list
                if tables.contains("bal") {
                    DataTable(headers: [weekOf, model.t("stats.balance")], rows: bal.map { [Fmt.shortDate($0["week_start"].str), "\($0["cp_percent"].str)%"] })
                } else {
                    LinesChart(series: [LineSeries(name: model.t("stats.balance"), color: Color(hex: "#8FB89A"), values: bal.map { $0["cp_percent"].n })],
                               labels: bal.map { Fmt.shortDate($0["week_start"].str) }, height: 190, unit: "%", maxY: 100,
                               reference: (Double(minP), model.t("stats.balanced_marker", ["min": minP])))
                }
            }
        }
        styleCard(st)
    }

    @ViewBuilder private func lpLines(_ st: JSON) -> some View {
        let series = st["lp_lines"].list.filter { l in l["points"].list.contains { $0["lp"].n > 0 } }
        if let first = series.first {
            let labels = first["points"].list.map { Fmt.shortDate($0["date"].str) }
            let data = series.map { l in LineSeries(name: l["name"].str, color: Color(hex: l["color"].str), values: l["points"].list.map { $0["lp"].n }) }
            card {
                ChartHead(title: model.t("stats.lp_lines"), sub: model.t("stats.lp_lines_note"), tableID: "lp", tables: $tables)
                if tables.contains("lp") {
                    DataTable(headers: [model.t("champions.title"), "LP"], rows: series.map { [$0["name"].str, $0["points"].list.last?["lp"].str ?? "0"] })
                } else {
                    LinesChart(series: data, labels: labels, height: 230, unit: "LP")
                    ChartLegend(items: data.map { ($0.name, $0.color) })
                }
            }
        }
    }

    private func styleCard(_ st: JSON) -> some View {
        let label = st["play_style"].str
        let d = st["play_style_detail"]
        return DecoFrame(tone: .quiet) {
            HStack(alignment: .top, spacing: 20) {
                ZStack {
                    DecoShape(cut: 8).fill(p.gold.color(0.12))
                    DecoShape(cut: 8).strokeBorder(p.lineStrong, lineWidth: 1)
                    Image(systemName: "sparkles").font(.system(size: 22)).foregroundStyle(p.goldHi.color)
                }
                .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.t("stats.play_style")).font(.body(12.5, .medium)).foregroundStyle(p.slate.color)
                    Text(label).font(.display(22)).foregroundStyle(p.goldHi.color)
                    Text(model.t("play_styles.\(label)")).font(.body(14)).foregroundStyle(p.slate.color)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 6) {
                    if d["weeks"].i > 0 {
                        fact("\(d["weeks_met"].i)/\(d["weeks"].i)", model.t("stats.fact_goal_weeks"))
                        fact("\(d["balanced_weeks"].i)/\(d["weeks"].i)", model.t("stats.fact_balanced_weeks"))
                    }
                    if d.has("early_share") { fact("\(Int((d["early_share"].n * 100).rounded()))%", model.t("stats.fact_early")) }
                }
            }
        }
        .padding(.top, 18)
    }

    private func fact(_ n: String, _ text: String) -> some View {
        Text.join(Text(n).fontWeight(.semibold).foregroundStyle(p.ivory.color), Text(" \(text)").foregroundStyle(p.slate.color))
            .font(.body(13)).monospacedDigit()
    }
}
