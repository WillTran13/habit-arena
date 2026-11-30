// The remaining overlays (overlays.js): the season story (recap and Year Wrapped), the claim
// of a wish (ask, then the stamp and the countdown), a built World project, the chapter
// reader, a Legend's page, and the season opening.

import ArenaCore
import SwiftUI

struct LayerView: View {
    var layer: Layer
    var body: some View {
        switch layer {
        case let .story(kind, title, cards, index): StoryView(kind: kind, title: title, cards: cards, index: index)
        case let .claimWon(wish, before, after, actionID): ClaimWonView(wish: wish, before: before, after: after, actionID: actionID)
        case let .built(project, region, actionID): BuiltView(project: project, region: region, actionID: actionID)
        case let .reveal(pages, index): RevealView(pages: pages, index: index)
        }
    }
}

// MARK: - Story (Season Recap, Year Wrapped)

// MARK: - Claim a wish

struct ClaimSheet: View {
    var wish: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var busy = false
    var body: some View {
        let bal = (model.pageData["shop"] ?? .null).at("embers.balance").on ? (model.pageData["shop"] ?? .null).at("embers.balance").i : model.state.at("embers.balance").i
        VStack(spacing: 14) {
            EmberGem(size: 84, large: true).shadow(color: Color(hex: "#ff7a1a", 0.4), radius: 18).padding(.top, 8)
            Text(model.t("rewards.confirm_title")).font(.display(21)).foregroundStyle(p.ivory.color)
            Text(wish["name"].str).font(.body(17, .semibold)).foregroundStyle(p.goldHi.color)
            Text(model.t("rewards.confirm_body", ["name": wish["name"].str, "price": grouped(wish["price"].i), "left": grouped(bal - wish["price"].i)]))
                .font(.body(14)).foregroundStyle(p.slate.color).multilineTextAlignment(.center).frame(maxWidth: 380)
            HStack(spacing: 10) {
                Button(model.t("rewards.confirm_no")) { model.sheet = nil }.arenaButton().keyboardShortcut(.cancelAction)
                Button { Task { await claim(bal) } } label: { HStack(spacing: 6) { EmberGem(size: 15); Text(model.t("rewards.confirm_yes")) } }
                    .arenaButton(.gold).keyboardShortcut(.defaultAction).disabled(busy).writes(model)
            }
            .padding(.top, 8)
        }
        .padding(30)
        .frame(width: 460)
        .background(p.modalBg.color)
        // The fanfare is made now, so it plays the moment the claim is written.
        .onAppear { SoundPlayer.shared.prepare(.claim) }
    }

    private func claim(_ bal: Int) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        guard let r = await model.post("/api/shop/claim", ["id": wish["id"]]) else { return }
        model.pageData["shop"] = r["shop"]
        model.sheet = nil
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.35)) {
            model.layer = .claimWon(wish: wish, before: r["balance_before"].i, after: r.at("shop.embers.balance").i, actionID: r["action"]["id"].string)
        }
    }
}

/// Sparks rising behind a claimed reward; fixed per index, so a redraw does not jump.
private struct Sparks: View {
    var count = 30
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduce)) { ctx in
            Canvas { g, sz in
                let t = ctx.date.timeIntervalSinceReferenceDate
                for i in 0..<count {
                    let x = Double((i * 37) % 100) / 100, delay = Double((i * 53) % 23) / 10, s = Double(3 + (i * 7) % 5)
                    let drift = Double((i * 29) % 60 - 30)
                    let k = ((t + delay) / 4.6).truncatingRemainder(dividingBy: 1)
                    let px = x * sz.width + drift * k, py = sz.height * (1 - k)
                    let a = k < 0.15 ? k / 0.15 : (1 - k) / 0.85
                    g.fill(Path(ellipseIn: CGRect(x: px, y: py, width: s, height: s)), with: .color(Color(hex: "#FFB02E", 0.7 * a)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct ClaimWonView: View {
    var wish: JSON
    var before: Int
    var after: Int
    var actionID: String?
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var seasonPalette
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// A dark screen: a light season draws it in the tower's dark colors (as Victory does).
    private var p: Palette { seasonPalette.isLight ? .base : seasonPalette }
    @State var shown = 0
    @State var stamped = false
    var body: some View {
        ZStack {
            Color(hex: "#020610", 0.9).ignoresSafeArea()
            Sparks().ignoresSafeArea()
            VStack(spacing: 12) {
                ZStack {
                    Rays(count: 24, alpha: 0.12).frame(width: 300, height: 300)
                        .mask(RadialGradient(colors: [.white, .clear], center: .center, startRadius: 30, endRadius: 150))
                    Circle().strokeBorder(Color(hex: "#F2A33A", 0.5), lineWidth: 1.5).frame(width: 190, height: 190)
                        .scaleEffect(stamped ? 1 : 1.4).opacity(stamped ? 1 : 0)
                    EmberGem(size: 156, large: true).shadow(color: Color(hex: "#ff7a1a", 0.55), radius: 30)
                        .scaleEffect(stamped ? 1 : 0.6).opacity(stamped ? 1 : 0)
                }
                .frame(height: 230)
                Text(model.t("rewards.won_title").uppercased()).font(.display(15, bold: true)).tracking(4).foregroundStyle(Color(hex: "#F2A33A"))
                    .rotationEffect(.degrees(stamped ? -4 : -14)).scaleEffect(stamped ? 1 : 1.8).opacity(stamped ? 1 : 0)
                Text(wish["name"].str).font(.display(28)).foregroundStyle(p.ivory.color).multilineTextAlignment(.center)
                Text("−\(grouped(wish["price"].i)) \(model.t("rewards.embers"))").font(.body(16, .semibold)).monospacedDigit().foregroundStyle(p.goldHi.color)
                Text(wish["hours"].on ? model.t("rewards.won_line", ["h": wish["hours"]]) : model.t("rewards.won_line_no_hours"))
                    .font(.body(14)).foregroundStyle(p.slate.color).multilineTextAlignment(.center).frame(maxWidth: 420)
                Text.join(Text(grouped(shown)).monospacedDigit().fontWeight(.semibold).foregroundStyle(p.ivory.color), Text(model.t("rewards.won_left", ["n": ""])).foregroundStyle(p.slate.color))
                    .font(.body(14)).contentTransition(.numericText(value: Double(shown)))
                Button(model.t("rewards.won_continue")) { close() }.arenaButton(.gold).keyboardShortcut(.defaultAction).padding(.top, 10)
                if let actionID {
                    Button { close(); Task { await model.undo(actionID) } } label: { HStack { Image(systemName: "arrow.uturn.backward"); Text(model.t("common.undo")) } }
                        .arenaButton(.ghost, .sm)
                }
            }
            .padding(40)
        }
        .environment(\.palette, p)
        .environment(\.colorScheme, .dark)
        .onAppear { run() }
    }

    private func run() {
        shown = before
        if reduce { stamped = true; shown = after; return }
        withAnimation(.spring(duration: 0.55, bounce: 0.35).delay(0.15)) { stamped = true }
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            let steps = 34
            for i in 1...steps {
                let k = Double(i) / Double(steps)
                let eased = 1 - pow(1 - k, 3)
                withAnimation(.linear(duration: 0.03)) { shown = Int((Double(before) + Double(after - before) * eased).rounded()) }
                try? await Task.sleep(for: .milliseconds(32))
            }
            shown = after
        }
    }
    private func close() { withAnimation(.easeOut(duration: 0.2)) { model.layer = nil } }
}

struct BuiltView: View {
    var project: JSON
    var region: JSON
    var actionID: String?
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var shown = false
    var body: some View {
        let rc = RegionColors.of(region["colors"], p)
        var pj = project
        pj["done"] = true
        pj["pct"] = 100
        return ZStack {
            rc.bg.mix(RGB(0, 0, 0), 0.55).color(0.94).ignoresSafeArea()
            Sparks().ignoresSafeArea()
            VStack(spacing: 12) {
                ZStack {
                    Rays(count: 24, alpha: 0.12).frame(width: 340, height: 340)
                        .mask(RadialGradient(colors: [.white, .clear], center: .center, startRadius: 30, endRadius: 170))
                    ProjectArt(p: pj, colors: rc).frame(width: 300)
                        .shadow(color: .black.opacity(0.5), radius: 30, y: 18)
                        .scaleEffect(shown ? 1 : 0.85).opacity(shown ? 1 : 0)
                }
                .frame(height: 250)
                Text(model.t("rewards.built_label").uppercased()).font(.display(14, bold: true)).tracking(4).foregroundStyle(rc.primary.color)
                Text(model.t("rewards.built_title", ["region": region["name"].str])).font(.body(14)).foregroundStyle(rc.text.color(0.75))
                Text(project["name"].str).font(.display(28)).foregroundStyle(rc.text.color)
                Text(project["built"].str).font(.system(size: 15, design: .serif)).italic().foregroundStyle(rc.text.color(0.85))
                    .multilineTextAlignment(.center).frame(maxWidth: 460)
                HStack(spacing: 6) { EmberGem(size: 18); Text(model.t("rewards.built_cost", ["n": grouped(project["cost"].i)])) }
                    .font(.body(14, .semibold)).foregroundStyle(rc.text.color(0.9)).padding(.bottom, 12)
                Button(model.t("rewards.built_continue")) { close() }.arenaButton(.gold).keyboardShortcut(.defaultAction)
                if let actionID {
                    Button { close(); Task { await model.undo(actionID) } } label: { HStack { Image(systemName: "arrow.uturn.backward"); Text(model.t("common.undo")) } }
                        .arenaButton(.ghost, .sm)
                }
            }
            .padding(40)
        }
        .environment(\.colorScheme, rc.light ? .light : .dark)
        .onAppear { withAnimation(.spring(duration: 0.6, bounce: 0.3).delay(0.1)) { shown = true } }
    }
    private func close() { withAnimation(.easeOut(duration: 0.2)) { model.layer = nil } }
}

// MARK: - Campaign: chapter reader, Legend, season opening

@MainActor private func campaignSeason(_ model: AppModel, _ key: String) -> JSON? {
    let c = model.pageData["campaign"] ?? .null
    if c.at("current.key").str == key { return c["current"] }
    return c["past"].list.first { $0["key"].str == key }
}

struct ChapterSheet: View {
    var key: String
    var n: Int
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let s = campaignSeason(model, key)
        let list = s?["chapters"].list ?? []
        let i = list.firstIndex { $0["n"].i == n }
        VStack(alignment: .leading, spacing: 0) {
            if let s, let i {
                let ch = list[i]
                HStack {
                    Text("\(s["name"].str) · \(model.t("campaign.chapter_label", ["n": roman(ch["n"].i)]))").font(.body(12.5, .semibold)).foregroundStyle(p.gold.color)
                    Spacer()
                    IconButton(symbol: "xmark", label: model.t("common.close")) { model.sheet = nil }.keyboardShortcut(.cancelAction)
                }
                Text(ch["title"].str).font(.display(28)).foregroundStyle(p.ivory.color).padding(.top, 6)
                HStack(spacing: 12) {
                    Rectangle().fill(p.lineStrong).frame(height: 1)
                    Emblem(kind: s["kind"].str, size: 22)
                    Rectangle().fill(p.lineStrong).frame(height: 1)
                }
                .padding(.vertical, 18)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(paragraphs(ch["text"].str).enumerated()), id: \.offset) { _, para in
                            Text(para).font(.system(size: 16, design: .serif)).lineSpacing(5).foregroundStyle(p.ivory.color(0.92))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 460)
                .id(n)
                HStack {
                    if i > 0 {
                        Button { model.sheet = .chapter(key: key, n: list[i - 1]["n"].i) } label: { HStack { Image(systemName: "chevron.left"); Text(model.t("campaign.chapter_prev")) } }.arenaButton(.ghost)
                    }
                    Spacer()
                    if i + 1 < list.count {
                        Button { model.sheet = .chapter(key: key, n: list[i + 1]["n"].i) } label: { HStack { Text(model.t("campaign.chapter_next")); Image(systemName: "chevron.right") } }
                            .arenaButton(.gold).keyboardShortcut(.defaultAction)
                    } else {
                        Button(model.t("common.done")) { model.sheet = nil }.arenaButton(.gold).keyboardShortcut(.defaultAction)
                    }
                }
                .padding(.top, 22)
                .onAppear { Seen.markRead(key, n) }
                .onChange(of: n) { _, v in Seen.markRead(key, v) }
            } else {
                ProgressView()
            }
        }
        .padding(34)
        .frame(width: 640)
        .background(p.modalBg.color)
    }

    private func paragraphs(_ text: String) -> [String] {
        text.components(separatedBy: "\n").reduce(into: [""]) { acc, line in
            if line.trimmingCharacters(in: .whitespaces).isEmpty { if !(acc.last ?? "").isEmpty { acc.append("") } }
            else { acc[acc.count - 1] += (acc[acc.count - 1].isEmpty ? "" : "\n") + line }
        }
        .filter { !$0.isEmpty }
    }
}

struct LegendSheet: View {
    var id: String
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let w = (model.pageData["campaign"] ?? .null)["world"]
        let lg = w["legends"].list.first { $0["id"].str == id }
        SheetFrame(title: lg?["name"].str ?? model.t("campaign.tabs.legends"), width: 640) {
            if let lg {
                let known = Dictionary(w["legends"].list.map { ($0["id"].str, $0["name"].str) }, uniquingKeysWith: { a, _ in a })
                let region = w["regions"].list.first { $0["id"].str == lg["region"].str }
                let debut = campaignSeason(model, lg["debut"].str)
                let full = !lg["ties"].list.isEmpty || lg["verse"].on
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 16) {
                            Monogram(name: lg["name"].str, size: 64)
                            VStack(alignment: .leading, spacing: 3) {
                                if lg["title"].on { Text(lg["title"].str).font(.body(14, .semibold)).foregroundStyle(p.gold.color) }
                                Text([region.map { model.t("campaign.from_region", ["region": $0["name"].str]) }, debut.map { model.t("campaign.met_in", ["season": $0["name"].str]) }]
                                    .compactMap { $0 }.joined(separator: " · "))
                                    .font(.body(13)).foregroundStyle(p.faint.color)
                            }
                        }
                        Text(lg["about"].str).font(.body(15)).foregroundStyle(p.ivory.color)
                        ForEach(Array(lg["bio"].list.enumerated()), id: \.offset) { _, x in Text(x.str).font(.body(14)).foregroundStyle(p.slate.color) }
                        if !full {
                            HStack(spacing: 6) { Image(systemName: "lock"); Text(model.t("campaign.legend_more_later")) }.font(.body(12.5)).foregroundStyle(p.faint.color)
                        }
                        let quotes = lg["quotes"].list
                        if !quotes.isEmpty {
                            Text(model.t("campaign.quotes")).font(.body(12, .semibold)).foregroundStyle(p.gold.color).padding(.top, 6)
                            ForEach(Array(quotes.enumerated()), id: \.offset) { _, q in
                                HStack(spacing: 12) {
                                    Rectangle().fill(p.gold.color).frame(width: 2)
                                    Text(q.str).font(.system(size: 14.5, design: .serif)).italic().foregroundStyle(p.ivory.color(0.9))
                                }
                                .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        if lg["verse"].on { Verse(verse: lg["verse"], center: true).padding(.vertical, 8) }
                        let ties = lg["ties"].list
                        if !ties.isEmpty {
                            Text(model.t("campaign.ties")).font(.body(12, .semibold)).foregroundStyle(p.gold.color).padding(.top, 6)
                            ForEach(Array(ties.enumerated()), id: \.offset) { _, tie in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(known[tie[0].str] ?? model.t("campaign.tie_unknown")).font(.body(13.5, .semibold)).foregroundStyle(p.ivory.color)
                                    Text(tie[1].str).font(.body(13.5)).foregroundStyle(p.slate.color)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 520)
            } else {
                Text(model.t("campaign.legends_empty")).font(.body(14)).foregroundStyle(p.slate.color)
            }
        } foot: {
            Button(model.t("common.close")) { model.sheet = nil }.arenaButton().keyboardShortcut(.defaultAction)
        }
    }
}

/// The season opening: the last season's ending (once), then the new season's mark, name and
/// invocation. The ending wears the old season's colors; Continue turns the world to the new one.
struct RevealView: View {
    var pages: [JSON]
    var index: Int
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State var lines = 0

    var body: some View {
        let page = index < pages.count ? pages[index] : .null
        let s = page["season"]
        let colors = s.at("theme.colors")
        let pal = colors.on ? Palette.campaign(Dictionary(colors.objectValue.pairs.compactMap { k, v in v.string.map { (k, $0) } }, uniquingKeysWith: { a, _ in a }),
                                               mode: s.at("theme.mode").str) : model.palette
        let last = index >= pages.count - 1
        ZStack {
            pal.abyss.color.ignoresSafeArea()
            RadialGradient(colors: [pal.gold.color(0.22), .clear], center: .center, startRadius: 10, endRadius: 520).ignoresSafeArea()
            VStack(spacing: 16) {
                HStack { Spacer(); Button(model.t("campaign.reveal_skip")) { close() }.arenaButton(.ghost, .sm) }.padding(24)
                Spacer()
                if page["kind"].str == "epilogue" {
                    Text(model.t("campaign.reveal_end", ["name": s["name"].str])).font(.body(13, .semibold)).foregroundStyle(pal.gold.color)
                    verse(s["epilogue"], pal)
                    if s["gift"].on {
                        HStack(spacing: 6) { Image(systemName: "diamond"); Text(model.t("campaign.reveal_gift", ["name": s.at("gift.name").str])) }
                            .font(.body(14, .semibold)).foregroundStyle(pal.goldHi.color).padding(.top, 12)
                        Text(s.at("gift.lore").str).font(.system(size: 14, design: .serif)).italic().foregroundStyle(pal.slate.color)
                            .multilineTextAlignment(.center).frame(maxWidth: 460)
                    }
                } else {
                    Emblem(kind: s["kind"].str, size: 180, tier: s["saga"].i, draw: true)
                    Text("\(page["saga"].on ? model.t("campaign.tier", ["n": roman(page.at("saga.tier").i), "name": page.at("saga.name").str]) : model.t("campaign.reveal_tier", ["n": roman(s["saga"].i)])) · \(model.t("campaign.kinds.\(s["kind"].str)"))")
                        .font(.body(13, .semibold)).foregroundStyle(pal.gold.color)
                    Text(s["name"].str).font(.display(44, bold: true)).foregroundStyle(pal.ivory.color).multilineTextAlignment(.center)
                    Text(s["tagline"].str).font(.system(size: 17, design: .serif)).italic().foregroundStyle(pal.slate.color).multilineTextAlignment(.center)
                    verse(s["invocation"], pal)
                }
                Spacer()
                Group {
                    if last {
                        Button(page["kind"].str == "epilogue" ? model.t("common.done") : model.t("campaign.reveal_enter")) { close() }
                    } else {
                        Button { next() } label: { HStack { Text(model.t("campaign.reveal_continue")); Image(systemName: "chevron.right") } }
                    }
                }
                .arenaButton(.gold, .lg).keyboardShortcut(.defaultAction).padding(.bottom, 44)
            }
            .environment(\.palette, pal)
        }
        .environment(\.colorScheme, pal.scheme)
        .id(index)
        .transition(.opacity)
        .onAppear { mark(page); play() }
    }

    private func verse(_ v: JSON, _ pal: Palette) -> some View {
        let all = v["lines"].list.map(\.str)
        return VStack(spacing: 5) {
            if v["title"].on { Text(v["title"].str).font(.display(16)).foregroundStyle(pal.goldHi.color).padding(.bottom, 4) }
            ForEach(Array(all.enumerated()), id: \.offset) { i, l in
                Text(l.isEmpty ? " " : l).font(.system(size: 16, design: .serif)).italic().foregroundStyle(pal.ivory.color(0.92))
                    .opacity(reduce || i < lines ? 1 : 0).offset(y: reduce || i < lines ? 0 : 6)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.top, 10)
    }

    private func play() {
        let n = pages.indices.contains(index) ? max(pages[index].at("season.invocation.lines").list.count, pages[index].at("season.epilogue.lines").list.count) : 0
        if reduce { lines = n; return }
        lines = 0
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            for i in 1...max(1, n) {
                withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.5)) { lines = i }
                try? await Task.sleep(for: .milliseconds(260))
            }
        }
    }

    private func mark(_ page: JSON) {
        let key = page.at("season.key").str
        if page["kind"].str == "epilogue" { Seen.setEpilogue(key) } else { Seen.setReveal(key) }
    }
    private func next() { withAnimation(.easeInOut(duration: 0.6)) { model.layer = .reveal(pages: pages, index: index + 1) } }
    private func close() { withAnimation(.easeOut(duration: 0.3)) { model.layer = nil } }
}
