// The match on the Lock Screen and in the Dynamic Island. The clock counts down to the planned
// end, then counts up; a paused match shows the time left, standing still.

import ActivityKit
import SwiftUI
import WidgetKit

@main
struct LiteWidgets: WidgetBundle {
    var body: some Widget { MatchLiveActivity() }
}

struct MatchLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MatchActivityAttributes.self) { ctx in
            HStack(spacing: 14) {
                Circle().fill(color(ctx.attributes.colorHex)).frame(width: 12, height: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ctx.attributes.champion).font(.headline)
                    Text(ctx.state.pausedLeft != nil ? ctx.attributes.pausedWord : "\(ctx.attributes.plannedMinutes) min")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                clock(ctx.state, ctx.attributes).font(.system(size: 34, weight: .light, design: .rounded))
            }
            .padding(16)
            .activityBackgroundTint(Color.black.opacity(0.55))
            .activitySystemActionForegroundColor(gold)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(ctx.attributes.champion, systemImage: "timer").font(.caption).foregroundStyle(gold)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    clock(ctx.state, ctx.attributes).font(.title3.weight(.light))
                }
            } compactLeading: {
                Image(systemName: "timer").foregroundStyle(color(ctx.attributes.colorHex))
            } compactTrailing: {
                clock(ctx.state, ctx.attributes).frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "timer").foregroundStyle(gold)
            }
        }
    }

    @ViewBuilder
    private func clock(_ s: MatchActivityAttributes.ContentState, _ a: MatchActivityAttributes) -> some View {
        // One "now" for the check and the range: two calls could straddle the end time, and a
        // range that ends before it starts stops the widget.
        let now = Date()
        if let left = s.pausedLeft {
            Text(Duration.seconds(left).formatted(.time(pattern: .minuteSecond))).monospacedDigit()
        } else if s.ends > now {
            Text(timerInterval: now...s.ends, countsDown: true).monospacedDigit().multilineTextAlignment(.trailing)
        } else {
            Text(s.ends, style: .timer).monospacedDigit().multilineTextAlignment(.trailing)
        }
    }

    private var gold: Color { Color(red: 0.78, green: 0.66, blue: 0.43) }
    private func color(_ hex: String) -> Color {
        var s = hex
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return gold }
        return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
