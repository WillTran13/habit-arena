// The charts every page shares (static/js/charts.js), drawn with Swift Charts: thin bars with
// rounded tops, 2-point lines, a 5-step gold heatmap, a split bar, a legend for 2+ series, a
// hover tip on every mark, and a table view of the same numbers.

import ArenaCore
import Charts
import SwiftUI

// MARK: - Heads and tables

/// A chart's title, its note, and the Show table toggle.
struct ChartHead: View {
    var title: String
    var sub: String? = nil
    var tableID: String? = nil
    @Binding var tables: Set<String>
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                if let sub, !sub.isEmpty { Text(sub).font(.body(12.5)).foregroundStyle(p.faint.color) }
            }
            Spacer()
            if let id = tableID {
                let on = tables.contains(id)
                Button {
                    withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.25)) { if on { tables.remove(id) } else { tables.insert(id) } }
                } label: { HStack(spacing: 6) { Image(systemName: "tablecells"); Text(on ? model.t("common.hide") : model.t("stats.table")) } }
                    .arenaButton(.ghost, .sm)
            }
        }
    }
}

/// table() in charts.js: the exact values, for reading and for screen readers.
struct DataTable: View {
    var headers: [String]
    var rows: [[String]]
    @Environment(\.palette) private var p
    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 0) {
            GridRow {
                ForEach(Array(headers.enumerated()), id: \.offset) { i, h in
                    Text(h).font(.body(12.5, .semibold)).foregroundStyle(p.slate.color)
                        .gridColumnAlignment(i == 0 ? .leading : .trailing)
                }
            }
            .padding(.vertical, 6)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                Divider().overlay(p.lineSoft)
                GridRow {
                    ForEach(Array(r.enumerated()), id: \.offset) { i, c in
                        Text(c).font(.body(13)).monospacedDigit().foregroundStyle(i == 0 ? p.ivory.color : p.slate.color)
                    }
                }
                .padding(.vertical, 5)
            }
        }
        .padding(.top, 10)
    }
}

/// A trend arrow with its tip (Weekly Checkup).
struct TrendIcon: View {
    var trend: String
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let (symbol, key, color): (String, String, Color) = switch trend {
        case "up": ("arrow.up.right", "checkup.trend_up", p.sage.color)
        case "down": ("arrow.down.right", "checkup.trend_down", p.amber.color)
        default: ("arrow.right", "checkup.trend_steady", p.faint.color)
        }
        Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(color).help(model.t(key))
    }
}

// MARK: - Bars

struct BarDatum: Identifiable {
    var id: Int
    var label: String
    var value: Double
    var highlight = false
    var tip: String
}

/// bars() in charts.js: gold bars, the newest one brighter, a tip on hover.
struct BarsChart: View {
    var data: [BarDatum]
    var height: CGFloat = 170
    /// The bars' color (gold when nil); the highlighted bar is always bright gold (charts.js).
    var color: Color? = nil
    @Environment(\.palette) private var p
    @State var selected: String? = nil

    var body: some View {
        let sel = selected.flatMap(Int.init)
        Chart {
            ForEach(data) { d in
                BarMark(x: .value("x", String(d.id)), y: .value("y", d.value), width: .ratio(0.55))
                    .foregroundStyle(d.highlight ? p.goldHi.color : (color ?? p.gold.color).opacity(sel == d.id ? 0.9 : 0.55))
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
            }
            if let sel, let d = data.first(where: { $0.id == sel }) {
                RuleMark(x: .value("x", String(d.id)))
                    .foregroundStyle(p.ivory.color(0.08))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        ChartTip(text: d.tip)
                    }
            }
        }
        .chartXSelection(value: $selected)
        .chartXAxis {
            AxisMarks { v in
                AxisValueLabel { Text(label(v.as(String.self))).font(.body(11)).foregroundStyle(p.faint.color) }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine().foregroundStyle(p.lineSoft)
                AxisValueLabel().font(.body(11)).foregroundStyle(p.faint.color)
            }
        }
        .frame(height: height)
    }

    private func label(_ s: String?) -> String {
        guard let s, let i = Int(s) else { return "" }
        return data.first { $0.id == i }?.label ?? ""
    }
}

/// The small dark tip a chart shows on hover.
struct ChartTip: View {
    var text: String
    @Environment(\.palette) private var p
    var body: some View {
        Text(text).font(.body(12, .medium)).foregroundStyle(p.ivory.color)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(p.toastBg.color, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.line, lineWidth: 1))
    }
}

// MARK: - Lines

struct LineSeries: Identifiable {
    var id: String { name }
    var name: String
    var color: Color
    var values: [Double]
}

/// lines() in charts.js: one 2-point line per series, a reference line, a crosshair tip.
struct LinesChart: View {
    var series: [LineSeries]
    var labels: [String]
    var height: CGFloat = 200
    var unit: String = ""
    var maxY: Double? = nil
    var reference: (value: Double, label: String)? = nil
    @Environment(\.palette) private var p
    @State var selected: Int? = nil

    var body: some View {
        Chart {
            ForEach(series) { s in
                ForEach(Array(s.values.enumerated()), id: \.offset) { i, v in
                    LineMark(x: .value("x", i), y: .value("y", v), series: .value("s", s.name))
                        .foregroundStyle(s.color)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }
            }
            if let r = reference {
                RuleMark(y: .value("ref", r.value))
                    .foregroundStyle(p.faint.color(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .annotation(position: .bottom, alignment: .trailing, spacing: 3) { Text(r.label).font(.body(11)).foregroundStyle(p.faint.color) }   // under the line: a week is rarely below it
            }
            if let i = selected, i >= 0, i < labels.count {
                RuleMark(x: .value("x", i))
                    .foregroundStyle(p.ivory.color(0.15))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        ChartTip(text: tip(i))
                    }
                ForEach(series) { s in
                    if i < s.values.count {
                        PointMark(x: .value("x", i), y: .value("y", s.values[i]))
                            .foregroundStyle(s.color).symbolSize(48)
                    }
                }
            }
        }
        .chartXSelection(value: $selected)
        .chartYScale(domain: 0...(maxY ?? max(1, series.flatMap(\.values).max() ?? 1) * 1.08))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) { v in
                AxisValueLabel { Text(xLabel(v.as(Int.self))).font(.body(11)).foregroundStyle(p.faint.color) }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine().foregroundStyle(p.lineSoft)
                AxisValueLabel().font(.body(11)).foregroundStyle(p.faint.color)
            }
        }
        .frame(height: height)
    }

    private func xLabel(_ i: Int?) -> String {
        guard let i, i >= 0, i < labels.count else { return "" }
        return labels[i]
    }
    private func tip(_ i: Int) -> String {
        let parts = series.compactMap { s -> String? in
            guard i < s.values.count else { return nil }
            return series.count > 1 ? "\(s.name) \(jsNumber(s.values[i])) \(unit)" : "\(jsNumber(s.values[i])) \(unit)"
        }
        return "\(labels[i]): " + parts.joined(separator: " · ")
    }
}

/// legend() in charts.js: shown for two or more series.
struct ChartLegend: View {
    var items: [(String, Color)]
    @Environment(\.palette) private var p
    var body: some View {
        if items.count > 1 {
            FlowRow(spacing: 16) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                    HStack(spacing: 6) { Capsule().fill(it.1).frame(width: 14, height: 3); Text(it.0) }
                        .font(.body(12.5)).foregroundStyle(p.slate.color)
                }
            }
            .padding(.top, 10)
        }
    }
}

// MARK: - Split bar

struct SplitPart {
    var label: String
    var value: Double
    var color: Color
}

/// split() in charts.js: shares of a whole, 2-point gaps between parts, a legend with values.
struct SplitBar: View {
    var parts: [SplitPart]
    @Environment(\.palette) private var p
    var body: some View {
        let total = max(1, parts.reduce(0) { $0 + $1.value })
        let shown = parts.filter { $0.value > 0 }
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { g in
                let gaps = CGFloat(max(0, shown.count - 1)) * 2
                HStack(spacing: 2) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { _, part in
                        Rectangle().fill(part.color)
                            .frame(width: max(2, (g.size.width - gaps) * part.value / total))
                            .help("\(part.label): \(jsNumber(part.value)) (\(Int((part.value / total * 100).rounded()))%)")
                    }
                }
            }
            .frame(height: 10)
            .background(p.track.color)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            FlowRow(spacing: 14) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(part.color).frame(width: 10, height: 10)
                        Text(part.label).foregroundStyle(p.slate.color)
                        Text(jsNumber(part.value)).fontWeight(.semibold).foregroundStyle(p.ivory.color).monospacedDigit()
                    }
                    .font(.body(12.5))
                }
            }
        }
    }
}

// MARK: - Heatmap

/// heatmap() in charts.js: a column per week starting on Monday, a 5-step gold ramp.
struct Heatmap: View {
    var cells: JSON
    var cell: CGFloat = 11
    /// Month names over the columns and Mon, Wed, Fri down the side (the Stats page).
    var labels = false
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let list = cells.list
        if !list.isEmpty {
            let maxV = max(1, list.map { $0["minutes"].n }.max() ?? 1)
            let pad = Fmt.day(list[0]["date"].str)?.pythonWeekday ?? 0
            let slots: [JSON?] = Array(repeating: nil, count: pad) + list.map { Optional($0) }
            let weeks = stride(from: 0, to: slots.count, by: 7).map { Array(slots[$0..<min(slots.count, $0 + 7)]) }
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 6) {
                    if labels {
                        VStack(alignment: .trailing, spacing: 3) {
                            Color.clear.frame(width: 1, height: 14)   // a width, or the column would take half the row
                            ForEach(0..<7, id: \.self) { d in
                                Text(d % 2 == 0 && d < 6 ? String(Fmt.weekdays[d].prefix(3)) : "")
                                    .font(.body(10.5)).foregroundStyle(p.faint.color).frame(height: cell)
                            }
                        }
                    }
                    MaybeScroll(axes: .horizontal, anchor: .trailing) {
                        VStack(alignment: .leading, spacing: 3) {
                            if labels {
                                HStack(spacing: 3) {
                                    ForEach(weeks.indices, id: \.self) { w in
                                        Text(monthStart(weeks, w) ?? "").font(.body(10.5)).foregroundStyle(p.faint.color)
                                            .fixedSize().frame(width: cell, height: 14, alignment: .leading)
                                    }
                                }
                            }
                            HStack(alignment: .top, spacing: 3) {
                                ForEach(weeks.indices, id: \.self) { w in
                                    VStack(spacing: 3) {
                                        ForEach(weeks[w].indices, id: \.self) { d in
                                            if let c = weeks[w][d] {
                                                let m = c["minutes"].n
                                                RoundedRectangle(cornerRadius: cell > 12 ? 3 : 2).fill(ramp(level(m, maxV)))
                                                    .frame(width: cell, height: cell)
                                                    .help("\(Fmt.shortDate(c["date"].str)): \(Int(m)) \(model.t("common.min"))")
                                            } else {
                                                Color.clear.frame(width: cell, height: cell)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                HStack(spacing: 4) {
                    Text(model.t("stats.less"))
                    ForEach(0..<5, id: \.self) { i in RoundedRectangle(cornerRadius: 2).fill(ramp(i)).frame(width: 10, height: 10) }
                    Text(model.t("stats.more"))
                }
                .font(.body(11.5)).foregroundStyle(p.faint.color)
                .padding(.leading, labels ? 30 : 0)
            }
        }
    }

    /// The month's short name over the column that holds its 1st day. The first column names
    /// its own month when that month runs on for two more weeks or so.
    private func monthStart(_ weeks: [[JSON?]], _ w: Int) -> String? {
        let days = weeks[w].compactMap { $0.flatMap { Fmt.day($0["date"].str) } }
        if let one = days.first(where: { $0.day == 1 }) { return Fmt.months[one.month - 1] }
        if w == 0, let d = days.first, d.day <= 14 { return Fmt.months[d.month - 1] }
        return nil
    }

    private func level(_ m: Double, _ maxV: Double) -> Int {
        m <= 0 ? 0 : m < maxV * 0.25 ? 1 : m < maxV * 0.5 ? 2 : m < maxV * 0.75 ? 3 : 4
    }
    /// HEAT_RAMP: the track, gold at 28%, 52% and 78% over the track, then bright gold.
    private func ramp(_ i: Int) -> Color {
        switch i {
        case 0: p.track.color
        case 1: p.track.mix(p.gold, 0.28).color
        case 2: p.track.mix(p.gold, 0.52).color
        case 3: p.track.mix(p.gold, 0.78).color
        default: p.goldHi.color
        }
    }
}
