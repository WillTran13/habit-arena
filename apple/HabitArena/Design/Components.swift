// The shared pieces of every page (static/app.css section 5 and components.js), built once:
// the art deco frame with its stepped corners, buttons (gold, plain, ghost, icon), chips,
// meters, notices, key hints, section headers. Titles use Cinzel like the web app; body text
// uses SF Pro, the Mac's own face (plan section 7).

import AppKit
import CoreText
import SwiftUI

// MARK: - Type

enum Fonts {
    /// Cinzel ships inside the app (OFL), with the four title faces campaign seasons use
    /// (SeasonLook: the web app's static/fonts, as TTF). Registered once at launch.
    static func register() {
        guard let dir = Bundle.main.resourceURL else { return }
        for name in ["Cinzel-SemiBold", "Cinzel-Bold", "Syncopate-Bold", "CormorantGaramond-SemiBold", "Fraunces-SemiBold", "Nunito-ExtraBold"] {
            for sub in ["Fonts/", ""] {
                let url = dir.appendingPathComponent("\(sub)\(name).ttf")
                if FileManager.default.fileExists(atPath: url.path) {
                    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
                    break
                }
            }
        }
    }
}

extension Text {
    /// Styled runs in one Text, as `Text + Text` did (deprecated in macOS 26).
    static func join(_ parts: Text...) -> Text {
        guard var out = parts.first else { return Text(verbatim: "") }
        for part in parts.dropFirst() { out = Text("\(out)\(part)") }
        return out
    }
}

extension Font {
    /// The display face (Cinzel), for titles, ranks and the arena clock.
    static func display(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "Cinzel-Bold" : "Cinzel-SemiBold", size: size)
    }
    static func body(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
}

// MARK: - The art deco frame

/// A rectangle with the corners cut at 45 degrees (the web app's .frame clip-path). A campaign
/// season can change the cut, or round the corners (SeasonLook.frame).
struct DecoShape: InsettableShape {
    /// The corner cut; nil takes the season's (12 in the tower look).
    var cut: CGFloat? = nil
    var inset: CGFloat = 0
    /// Taken when the shape is made, so a new season draws its own corners.
    var geometry: FrameGeometry = FrameGeometry.current
    func path(in r0: CGRect) -> Path {
        let r = r0.insetBy(dx: inset, dy: inset)
        guard r.width > 0, r.height > 0 else { return Path() }
        if geometry.radius > 0 {
            // Round corners: an asked cut scales the radius (a cut of 8 is two thirds of 12).
            let full = geometry.radius * (cut ?? FrameGeometry.tower.cut) / FrameGeometry.tower.cut
            let rad = max(0, min(full - inset, min(r.width, r.height) / 2))
            return Path(roundedRect: r, cornerRadius: rad, style: .continuous)
        }
        let c = max(0, min((cut ?? geometry.cut) - inset * 0.4, min(r.width, r.height) / 2))
        var p = Path()
        p.move(to: CGPoint(x: r.minX + c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + c))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        p.closeSubpath()
        return p
    }
    func inset(by amount: CGFloat) -> DecoShape { var s = self; s.inset += amount; return s }
}

enum FrameTone { case strong, quiet, hex, custom(Color) }

/// A framed surface: lacquer inside, a gold hairline on the stepped edge.
struct DecoFrame<Content: View>: View {
    @Environment(\.palette) private var p
    @Environment(\.seasonLook) private var look
    var tone: FrameTone = .strong
    var fill: AnyShapeStyle? = nil
    var padding: EdgeInsets = EdgeInsets(top: 20, leading: 22, bottom: 20, trailing: 22)
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill ?? AnyShapeStyle(p.lacquer.color), in: DecoShape())
            .overlay { edge }
            .overlay { if let look { SeasonFrameMarks(look: look) } }
    }

    /// The hairline; a season with the iron frame makes a gold frame's edge iron (two points,
    /// gold going dark), and the neon border makes it glow.
    @ViewBuilder private var edge: some View {
        if let look, look.has("iron_frame"), goldTone {
            DecoShape().strokeBorder(LinearGradient(colors: [p.gold.color(0.55), p.lineColor.mix(RGB(0, 0, 0), 0.4).color(0.9)],
                                                    startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6)), lineWidth: 2)
        } else if let look, look.border == "neon-line" {
            DecoShape().strokeBorder(lineColor, lineWidth: 1).shadow(color: p.gold.color(0.4), radius: 5)
        } else {
            DecoShape().strokeBorder(lineColor, lineWidth: 1)
        }
    }

    private var goldTone: Bool {
        switch tone {
        case .strong, .quiet: return true
        case .hex, .custom: return false
        }
    }

    private var lineColor: Color {
        switch tone {
        case .strong: return p.lineStrong
        case .quiet: return p.line
        case .hex: return p.hex.color(0.45)
        case let .custom(c): return c
        }
    }
}

// MARK: - Buttons

enum ButtonKind { case plain, gold, ghost, hex }
enum ButtonSize { case sm, md, lg
    var height: CGFloat { switch self { case .sm: 30; case .md: 38; case .lg: 46 } }
    var font: CGFloat { switch self { case .sm: 13; case .md: 14; case .lg: 15 } }
    var hpad: CGFloat { switch self { case .sm: 11; case .md: 16; case .lg: 22 } }
}

/// The web app's .btn family, with the game feel: a quick press, a spring back (PressStyle).
struct ArenaButtonStyle: ButtonStyle {
    var kind: ButtonKind = .plain
    var size: ButtonSize = .md
    var prime = false
    @Environment(\.palette) private var p
    @Environment(\.isEnabled) private var enabled
    @State var hover = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body(size.font, kind == .gold ? .semibold : .medium))
            .lineLimit(1)
            .padding(.horizontal, size.hpad)
            .frame(height: size.height)
            .foregroundStyle(foreground)
            .background(background(pressed: configuration.isPressed), in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(border, lineWidth: 1))
            .shadow(color: kind == .gold && (hover || prime) ? p.gold.color(0.45) : .clear, radius: hover ? 10 : 6)
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .animation(configuration.isPressed ? .easeOut(duration: 0.07) : .spring(duration: 0.38, bounce: 0.3), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: hover)
            .opacity(enabled ? 1 : 0.45)
            .onHover { hover = $0 }
            .contentShape(Rectangle())
            .onChange(of: configuration.isPressed) { was, now in if was && !now && enabled { Sound.play(.tap) } }
    }

    private var foreground: Color {
        switch kind {
        case .gold: return p.goldInk.color
        case .ghost: return hover ? p.ivory.color : p.slate.color
        case .hex: return p.hexInk
        case .plain: return p.ivory.color
        }
    }
    private func background(pressed: Bool) -> AnyShapeStyle {
        switch kind {
        case .gold:
            let top = hover ? p.gold.mix(RGB(255, 255, 255), 0.45).color : p.goldTop
            return AnyShapeStyle(LinearGradient(stops: [.init(color: top, location: 0), .init(color: p.gold.color, location: 0.55),
                                                        .init(color: p.goldBottom, location: 1)], startPoint: .top, endPoint: .bottom))
        case .ghost: return AnyShapeStyle(hover ? p.ivory.color(0.05) : .clear)
        case .hex: return AnyShapeStyle(hover ? p.hex.color(0.08) : .clear)
        case .plain: return AnyShapeStyle(hover || pressed ? p.gold.color(0.06) : .clear)
        }
    }
    private var border: Color {
        switch kind {
        case .gold: return p.gold.mix(RGB(255, 255, 255), 0.45).color
        case .ghost: return .clear
        case .hex: return hover ? p.hex.color : p.hex.color(0.45)
        case .plain: return hover ? p.gold.color : p.lineStrong
        }
    }
}

extension View {
    /// A row of a ledger list (.hist-row): roomy, with a soft line under it.
    func ledgerRow() -> some View { modifier(LedgerRowStyle()) }

    func arenaButton(_ kind: ButtonKind = .plain, _ size: ButtonSize = .md, prime: Bool = false) -> some View {
        buttonStyle(ArenaButtonStyle(kind: kind, size: size, prime: prime))
    }
}

/// A square icon button (.icon-btn).
struct IconButton: View {
    var symbol: String
    var label: String
    var tint: Color? = nil
    var action: () -> Void
    @Environment(\.palette) private var p
    @State var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 32, height: 32)
                .foregroundStyle(tint ?? (hover ? p.ivory.color : p.slate.color))
                .background(hover ? p.ivory.color(0.06) : .clear, in: RoundedRectangle(cornerRadius: 3))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.88))
        .onHover { hover = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// The press of every pressable thing: a fast ease down, a spring back (feel.js).
struct PressStyle: ButtonStyle {
    var depth: CGFloat = 0.965
    /// The sound when the press ends (docs/SOUND.md: tap; a segmented control says select).
    var sound: SoundCue? = .tap
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? depth : 1)
            .animation(configuration.isPressed ? .easeOut(duration: 0.07) : .spring(duration: 0.38, bounce: 0.3), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { was, now in if was && !now, let sound { Sound.play(sound) } }
    }
}

// MARK: - Small pieces

enum ChipTone { case plain, gold, good, warn, hex }

struct Chip<Label: View>: View {
    var tone: ChipTone = .plain
    @ViewBuilder var label: Label
    @Environment(\.palette) private var p
    var body: some View {
        HStack(spacing: 6) { label }
            .font(.body(12, .medium))
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .foregroundStyle(fg)
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(border, lineWidth: 1))
    }
    private var fg: Color {
        switch tone { case .plain: p.slate.color; case .gold: p.goldHi.color; case .good: p.sageInk; case .warn: p.amberInk; case .hex: p.hexInk }
    }
    private var border: Color {
        switch tone {
        case .plain: p.ivory.color(0.12); case .gold: p.lineStrong; case .good: p.sage.color(0.45)
        case .warn: p.amber.color(0.5); case .hex: p.hex.color(0.45)
        }
    }
}

extension Chip where Label == Text {
    init(_ text: String, tone: ChipTone = .plain) { self.tone = tone; self.label = Text(text) }
}

struct Dot: View {
    var color: Color
    var size: CGFloat = 8
    var body: some View { Circle().fill(color).frame(width: size, height: size) }
}

/// A key hint (kbd).
struct Kbd: View {
    var key: String
    var onGold = false
    @Environment(\.palette) private var p
    var body: some View {
        Text(key)
            .font(.body(11, .medium))
            .padding(.horizontal, 5)
            .frame(minWidth: 20, minHeight: 17)
            .foregroundStyle(onGold ? p.goldInk.color : p.slate.color)
            .background(onGold ? Color(hex: "#1B1409", 0.12) : p.well.color, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(onGold ? Color(hex: "#1B1409", 0.25) : p.line, lineWidth: 1))
    }
}

/// A meter (.meter): a 6-point track with a filled part.
struct Meter: View {
    var value: Double
    var color: Color? = nil
    var height: CGFloat = 6
    @Environment(\.palette) private var p
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(p.track.color)
                Capsule().fill(color ?? p.gold.color)
                    .frame(width: max(0, min(1, value)) * g.size.width)
                    .animation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.6), value: value)
            }
        }
        .frame(height: height)
    }
}

enum NoticeTone { case plain, hex, sage, amber, lore }

/// A calm notice with an icon, a title, a body and actions.
struct Notice<Actions: View>: View {
    var tone: NoticeTone = .plain
    var symbol: String
    var title: String
    var bodyText: String? = nil
    /// A small Ember chip after the title ("+25 Embers").
    var badge: String? = nil
    @ViewBuilder var actions: Actions
    @Environment(\.palette) private var p
    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 19, weight: .regular)).foregroundStyle(iconColor).frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(title).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                    if let badge { Chip(tone: .gold) { EmberGem(size: 13); Text(badge) } }
                }
                if let bodyText, !bodyText.isEmpty {
                    Text(bodyText).font(.body(13.5)).foregroundStyle(p.slate.color).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            actions
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 3).fill(p.lacquer.color(0.7))
                // A chapter (.notice.lore): a gold wash from the left.
                if tone == .lore {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(colors: [p.gold.color(0.08), .clear], startPoint: .leading, endPoint: UnitPoint(x: 0.7, y: 0.5)))
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(border, lineWidth: 1))
    }
    private var iconColor: Color {
        switch tone { case .plain: p.gold.color; case .lore: p.goldHi.color; case .hex: p.hex.color; case .sage: p.sage.color; case .amber: p.amber.color }
    }
    private var border: Color {
        switch tone { case .plain: p.line; case .lore: p.gold.color(0.45); case .hex: p.hex.color(0.35); case .sage: p.sage.color(0.35); case .amber: p.amber.color(0.4) }
    }
}

extension Notice where Actions == EmptyView {
    init(tone: NoticeTone = .plain, symbol: String, title: String, bodyText: String? = nil) {
        self.tone = tone; self.symbol = symbol; self.title = title; self.bodyText = bodyText; self.actions = EmptyView()
    }
}

/// The section heading row: a Cinzel title on the left, notes and buttons on the right.
struct SectionHead<Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: Trailing
    @Environment(\.palette) private var p
    @Environment(\.seasonLook) private var look
    var body: some View {
        let face = look?.sectionTitle ?? (.display(18), 0)
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(face.font).tracking(face.tracking).foregroundStyle(p.ivory.color)
                if look?.has("gold_rule") == true { GoldRule() }
            }
            Spacer()
            trailing
        }
        .padding(.bottom, 14)
    }
}

extension SectionHead where Trailing == EmptyView {
    init(_ title: String) { self.title = title; self.trailing = EmptyView() }
}

/// A gold hairline that fades at both ends (.ornament).
struct Ornament: View {
    @Environment(\.palette) private var p
    var body: some View {
        LinearGradient(colors: [.clear, p.lineStrong, .clear], startPoint: .leading, endPoint: .trailing).frame(height: 1)
    }
}

/// A small "?" that explains a number (.help-dot).
struct HelpDot: View {
    var text: String
    @Environment(\.palette) private var p
    var body: some View {
        Text("?").font(.body(10.5, .semibold)).foregroundStyle(p.faint.color)
            .frame(width: 16, height: 16)
            .overlay(Circle().strokeBorder(p.line, lineWidth: 1))
            .help(text)
    }
}

/// The page title block used on every page.
struct PageHead<Trailing: View>: View {
    var title: String
    var sub: String? = nil
    @ViewBuilder var trailing: Trailing
    @Environment(\.palette) private var p
    @Environment(\.seasonLook) private var look
    var body: some View {
        let face = look?.pageTitle ?? (.display(30), 0)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(face.font).tracking(face.tracking).foregroundStyle(p.ivory.color)
                    if let sub, !sub.isEmpty { Text(sub).font(.body(14)).foregroundStyle(p.slate.color) }
                }
                Spacer()
                trailing
            }
            // In the layout, not over it: Today pulls its day line up into this padding.
            if look?.has("carved_relief") == true { ReliefBand().padding(.top, 14).opacity(0.9) }
        }
        .padding(.bottom, 26)
    }
}

extension PageHead where Trailing == EmptyView {
    init(title: String, sub: String? = nil) { self.title = title; self.sub = sub; self.trailing = EmptyView() }
}

/// A stat block: label, value, sub line.
struct StatBlock: View {
    var label: String
    var value: String
    var sub: String? = nil
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.body(12.5, .medium)).foregroundStyle(p.slate.color)
            Text(value).font(.body(26, .semibold)).monospacedDigit().foregroundStyle(p.ivory.color)
                .contentTransition(.numericText())
            if let sub, !sub.isEmpty { Text(sub).font(.body(12.5)).foregroundStyle(p.faint.color) }
        }
    }
}

/// A segmented control in the app's look (.seg).
struct Segmented: View {
    var options: [(String, String)]   // (value, label)
    @Binding var selection: String
    @Environment(\.palette) private var p
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { opt in
                Button { withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.25)) { selection = opt.0 } } label: {
                    Text(opt.1).font(.body(13, .medium))
                        .padding(.horizontal, 12).frame(height: 30)
                        .foregroundStyle(selection == opt.0 ? p.goldHi.color : p.slate.color)
                        .background(selection == opt.0 ? p.raised.color : .clear, in: RoundedRectangle(cornerRadius: 3))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(selection == opt.0 ? p.line : .clear, lineWidth: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle(depth: 0.975, sound: .select))
            }
        }
        .padding(3)
        .background(p.well.color, in: RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(p.ivory.color(0.08), lineWidth: 1))
    }
}

// MARK: - Snapshots

private struct SnapshottingKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// True while ./build.sh shots draws a view with ImageRenderer, which cannot draw AppKit
    /// controls (fields, menus, scroll views): those views draw a still look-alike instead.
    var snapshotting: Bool {
        get { self[SnapshottingKey.self] }
        set { self[SnapshottingKey.self] = newValue }
    }
}

/// A scroll view, or just its content while drawing a snapshot.
struct MaybeScroll<Content: View>: View {
    var axes: Axis.Set = .vertical
    var anchor: UnitPoint? = nil
    @ViewBuilder var content: Content
    @Environment(\.snapshotting) private var snap
    var body: some View {
        // A snapshot draws it all; the top-left stays put, as in a scroll view at its start.
        if snap { content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
        else { ScrollView(axes, showsIndicators: false) { content }.defaultScrollAnchor(anchor) }
    }
}

/// What a field or a menu shows, drawn without AppKit (snapshots only).
struct SnapField: View {
    var text: String
    var dim = false
    var width: CGFloat? = nil
    var height: CGFloat = 32
    var align: Alignment = .leading
    var chevron = false
    @Environment(\.palette) private var p
    var body: some View {
        let label = HStack(spacing: 6) {
            Text(text).font(.body(13.5)).foregroundStyle(dim ? p.placeholder.color : p.ivory.color).lineLimit(1)
            if chevron { Spacer(minLength: 4); Image(systemName: "chevron.up.chevron.down").font(.system(size: 10)).foregroundStyle(p.faint.color) }
        }
        .padding(.horizontal, 10)
        Group {
            if let width { label.frame(width: width, height: height, alignment: align) }
            else { label.frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: align) }
        }
        .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.ivory.color(0.1), lineWidth: 1))
    }
}

/// A text field in the app's look (.input).
struct ArenaField: View {
    var placeholder: String
    @Binding var text: String
    var onSubmit: () -> Void = {}
    /// Called when the field gets or loses the cursor (a form turns its one-key shortcuts off).
    var onFocus: ((Bool) -> Void)? = nil
    /// On a page (not in a sheet): Esc leaves the field (FieldExit in Shell.swift).
    var leaveOnEscape = false
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    @FocusState private var focused: Bool
    var body: some View {
        if snap { SnapField(text: text.isEmpty ? placeholder : text, dim: text.isEmpty, height: 40) } else { field }
    }
    private var field: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(p.placeholder.color))
            .textFieldStyle(.plain)
            .font(.body(14))
            .foregroundStyle(p.ivory.color)
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(focused ? p.gold.color : p.ivory.color(0.1), lineWidth: 1))
            .focused($focused)
            .onChange(of: focused) { _, now in onFocus?(now) }
            .onSubmit(onSubmit)
            .leavesOnEscape(leaveOnEscape)
    }
}

/// A labeled form field.
struct FieldBox<Content: View>: View {
    var label: String
    var hint: String? = nil
    @ViewBuilder var content: Content
    @Environment(\.palette) private var p
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.body(13, .semibold)).foregroundStyle(p.ivory.color)
            content
            if let hint, !hint.isEmpty { Text(hint).font(.body(12.5)).foregroundStyle(p.faint.color) }
        }
    }
}

struct LedgerRowStyle: ViewModifier {
    @Environment(\.palette) private var p
    func body(content: Content) -> some View {
        content
            .padding(.vertical, 10).padding(.horizontal, 2)
            .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
    }
}

/// A number with − and + beside it: the app's own stepper. It shows in snapshots, and VoiceOver
/// can step it like a native one.
struct NumberStepper<Label: View>: View {
    @Binding var value: Int
    var range: ClosedRange<Int>
    var step = 1
    @ViewBuilder var label: Label
    @Environment(\.palette) private var p
    var body: some View {
        HStack(spacing: 10) {
            label
            HStack(spacing: 0) {
                button("minus", value - step >= range.lowerBound) { value = max(range.lowerBound, value - step) }
                Rectangle().fill(p.lineSoft).frame(width: 1, height: 16)
                button("plus", value + step <= range.upperBound) { value = min(range.upperBound, value + step) }
            }
            .background(p.well.color, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(p.lineSoft, lineWidth: 1))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            @unknown default: break
            }
        }
    }
    private func button(_ symbol: String, _ enabled: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                .frame(width: 28, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.92))
        .foregroundStyle(enabled ? p.ivory.color : p.faint.color)
        .disabled(!enabled)
    }
}
