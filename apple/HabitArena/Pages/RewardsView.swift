// Rewards (static/js/views/rewards.js): Embers and the Wishlist, plus World projects. Embers
// come with every LP and CP point; you spend them on real things; LP and rank never go down.

import ArenaCore
import SwiftUI

struct RewardsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        let shop = model.pageData["shop"] ?? .null
        let tab = model.pageData["rewards_tab"]?.string ?? "wishlist"
        let pick = Binding<String>(get: { tab }, set: { v in withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.25)) { model.pageData["rewards_tab"] = .string(v) } })
        VStack(alignment: .leading, spacing: 0) {
            PageHead(title: model.t("rewards.title"), sub: model.t("rewards.sub"))
            if !shop["embers"].on {
                ProgressView()
            } else {
                EmberHero(e: shop["embers"])
                let built = shop.at("projects.built").list.count
                Segmented(options: [("wishlist", model.t("rewards.tabs.wishlist")),
                                    ("world", built > 0 ? "\(model.t("rewards.tabs.world")) · \(built)" : model.t("rewards.tabs.world"))],
                          selection: pick)
                    .padding(.top, 26).padding(.bottom, 22)
                if tab == "world" { WorldProjects(shop: shop) } else { Wishlist(shop: shop) }
            }
        }
        .task { await model.reloadPageData() }
        // An Undo elsewhere changes the balance: fetch the list again.
        .onChange(of: model.state.at("embers.balance").i) { _, v in
            if (model.pageData["shop"] ?? .null).at("embers.balance").i != v { Task { await model.reloadPageData() } }
        }
    }
}

private struct EmberHero: View {
    var e: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        DecoFrame {
            HStack(spacing: 34) {
                ZStack {
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduce)) { ctx in
                        Rays(count: 24, alpha: 0.09)
                            .rotationEffect(.degrees(reduce ? 0 : ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 120) * 3))
                    }
                    .frame(width: 210, height: 210)
                    .mask(RadialGradient(colors: [.white, .clear], center: .center, startRadius: 20, endRadius: 105))
                    EmberGem(size: 124, large: true)
                        .shadow(color: Color(hex: "#ff7a1a", 0.45), radius: 24)
                }
                .frame(width: 170, height: 170)
                VStack(alignment: .leading, spacing: 2) {
                    Text(grouped(e["balance"].i)).font(.display(64, bold: true)).monospacedDigit()
                        .foregroundStyle(LinearGradient(colors: [Color(hex: "#FFE3A1"), Color(hex: "#F2A33A")], startPoint: .top, endPoint: .bottom))
                        .contentTransition(.numericText(value: e["balance"].n))
                        .help(model.t("rewards.embers_help"))
                    Text(model.t("rewards.embers")).font(.display(16)).foregroundStyle(p.slate.color)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 12) {
                    StatBlock(label: model.t("rewards.earned", ["n": ""]).trimmingCharacters(in: .whitespaces), value: grouped(e["earned"].i))
                    StatBlock(label: model.t("rewards.spent", ["n": ""]).trimmingCharacters(in: .whitespaces), value: grouped(e["spent"].i))
                    if e["per_hour"].on { Text(model.t("rewards.per_hour", ["n": e["per_hour"]])).font(.body(12.5)).foregroundStyle(p.faint.color) }
                }
            }
        }
    }
}

private struct Wishlist: View {
    var shop: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var name = ""
    @State var price = ""
    @State var note = ""

    var body: some View {
        let e = shop["embers"]
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 0) {
                    SectionHead(title: model.t("rewards.list")) {
                        Text(model.t("rewards.claim_help")).font(.body(12.5)).foregroundStyle(p.faint.color)
                    }
                    let wishes = shop["wishes"].list
                    if wishes.isEmpty {
                        Text(model.t("rewards.empty")).font(.body(14)).foregroundStyle(p.slate.color)
                    } else {
                        VStack(spacing: 12) { ForEach(wishes, id: \.self["id"].str) { w in WishCard(w: w) } }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                DecoFrame(tone: .quiet) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(model.t("rewards.add_title")).font(.display(17)).foregroundStyle(p.ivory.color)
                        FieldBox(label: model.t("rewards.name")) { ArenaField(placeholder: model.t("rewards.name_ph"), text: $name) }
                        FieldBox(label: model.t("rewards.price"), hint: e["per_hour"].on ? model.t("rewards.per_hour", ["n": e["per_hour"]]) : nil) {
                            HStack(spacing: 8) { EmberGem(size: 16); ArenaField(placeholder: "", text: $price) }
                        }
                        FieldBox(label: model.t("rewards.note")) { ArenaField(placeholder: model.t("rewards.note_ph"), text: $note) { Task { await add() } } }
                        Button { Task { await add() } } label: { HStack { Image(systemName: "plus"); Text(model.t("rewards.add")) }.frame(maxWidth: .infinity) }
                            .arenaButton(.gold).padding(.top, 4).writes(model)
                    }
                }
                .frame(width: 320)
            }
            SectionHead(model.t("rewards.claimed")).padding(.top, 36)
            let claimed = shop["claimed"].list
            if claimed.isEmpty {
                Text(model.t("rewards.claimed_empty")).font(.body(14)).foregroundStyle(p.slate.color)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(claimed.enumerated()), id: \.offset) { _, w in
                        HStack(spacing: 14) {
                            Image(systemName: "checkmark.seal.fill").font(.system(size: 18)).foregroundStyle(p.gold.color)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(w["name"].str).font(.body(14, .medium)).foregroundStyle(p.ivory.color)
                                Text(model.t("rewards.claimed_on", ["date": Fmt.shortDate(w["claimed_day"].str)]) + (w["hours"].on ? " · \(model.t("rewards.hours_of_work", ["h": w["hours"]]))" : ""))
                                    .font(.body(12.5)).foregroundStyle(p.faint.color)
                            }
                            Spacer()
                            HStack(spacing: 5) { EmberGem(size: 15); Text(grouped(w["price"].i)).monospacedDigit() }.font(.body(13.5, .semibold)).foregroundStyle(p.slate.color)
                        }
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
                    }
                }
            }
        }
    }

    private func add() async {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        let body: JSON = ["name": .string(n), "price": .int(Int(price.trimmingCharacters(in: .whitespaces)) ?? 0), "note": .string(note)]
        guard let r = await model.post("/api/shop/wish", body) else { return }
        model.pageData["shop"] = r["shop"]
        name = ""; price = ""; note = ""
        model.toast(model.t("rewards.added_toast", ["name": r["wish"]["name"].str]), undo: r["action"]["id"].string)
    }
}

private struct WishCard: View {
    var w: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let ready = w["can_claim"].on
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(w["name"].str).font(.body(15, .semibold)).foregroundStyle(p.ivory.color)
                    if w["note"].on { Text(w["note"].str).font(.body(13)).foregroundStyle(p.slate.color) }
                }
                Spacer()
                HStack(spacing: 5) { EmberGem(size: 17); Text(grouped(w["price"].i)).monospacedDigit() }.font(.body(15, .semibold)).foregroundStyle(p.ivory.color)
            }
            Meter(value: w["progress_pct"].n / 100, color: ready ? Color(hex: "#F2A33A") : nil)
            HStack(spacing: 6) {
                if ready { Text(model.t("rewards.ready")).fontWeight(.semibold).foregroundStyle(p.goldHi.color) }
                else { Text(model.t("rewards.missing", ["n": grouped(w["missing"].i)])).foregroundStyle(p.slate.color) }
                if w["hours"].on { Text("· \(model.t("rewards.price_hours", ["h": w["hours"]]))").foregroundStyle(p.faint.color) }
                Spacer()
                IconButton(symbol: "square.and.pencil", label: "\(model.t("rewards.edit")): \(w["name"].str)") { model.sheet = .wish(id: w["id"].str) }.writes(model)
                IconButton(symbol: "xmark", label: "\(model.t("rewards.remove")): \(w["name"].str)") { Task { await remove() } }.writes(model)
                Button { model.sheet = .claim(wish: w) } label: { HStack(spacing: 6) { EmberGem(size: 14); Text(model.t("rewards.claim")) } }
                    .arenaButton(ready ? .gold : .plain, .sm).disabled(!ready).writes(model)
            }
            .font(.body(12.5))
        }
        .padding(16)
        .background(ready ? Color(hex: "#F2A33A", 0.07) : p.lacquer.color(0.6), in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(ready ? Color(hex: "#F2A33A", 0.45) : p.line, lineWidth: 1))
    }

    private func remove() async {
        guard let r = await model.post("/api/shop/wish/remove", ["id": w["id"]]) else { return }
        model.pageData["shop"] = r["shop"]
        model.toast(model.t("rewards.removed_toast", ["name": w["name"].str]), undo: r["action"]["id"].string)
    }
}

// MARK: - World projects

private struct WorldProjects: View {
    var shop: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let pr = shop["projects"]
        if !shop["projects_open"].on || pr["regions"].list.isEmpty {
            DecoFrame(tone: .quiet) {
                VStack(spacing: 18) {
                    HStack(spacing: 14) {
                        ForEach(["small", "medium", "large"], id: \.self) { size in
                            ProjectArt(p: ["id": .string("locked-\(size)"), "art": .string(["small": "lamp", "medium": "bridge", "large": "tower"][size] ?? "lamp"),
                                           "size": .string(size), "pct": 0], colors: RegionColors(bg: p.well, primary: p.gold, text: p.slate, light: p.isLight))
                                .frame(width: 150)
                        }
                    }
                    .opacity(0.55)
                    HStack(spacing: 6) {
                        Image(systemName: "lock")
                        Text(model.t("rewards.world_locked", ["date": shop["climb_starts"].on ? Fmt.longDate(shop["climb_starts"].str) : ""]))
                    }
                    .font(.body(14)).foregroundStyle(p.slate.color)
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(model.t("rewards.world_sub")).font(.body(14)).foregroundStyle(p.slate.color).padding(.bottom, 18)
                ForEach(Array(pr["regions"].list.reversed().enumerated()), id: \.offset) { _, r in RegionSection(r: r, shop: shop) }
            }
        }
    }
}

private struct RegionSection: View {
    var r: JSON
    var shop: JSON
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    var body: some View {
        let rc = RegionColors.of(r["colors"], p)
        let projects = r["projects"].list
        let built = projects.filter { $0["done"].on }.count
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                Emblem(kind: r["kind"].on ? r["kind"].str : "rite", size: 58, colors: r["colors"]["bg"].on ? r["colors"] : .null)
                VStack(alignment: .leading, spacing: 3) {
                    Text(r["name"].str).font(.display(20)).foregroundStyle(rc.text.color)
                    Text(r["feeling"].str).font(.system(size: 13.5, design: .serif)).italic().foregroundStyle(rc.text.color(0.75))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 4) { ForEach(Array(projects.enumerated()), id: \.offset) { _, pj in Circle().fill(pj["done"].on ? rc.primary.color : rc.text.color(0.18)).frame(width: 7, height: 7) } }
                    Text(model.t("rewards.built_of", ["n": built, "total": projects.count])).font(.body(12.5)).foregroundStyle(rc.text.color(0.75))
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14)], spacing: 14) {
                ForEach(projects, id: \.self["id"].str) { pj in ProjectCard(pj: pj, shop: shop, region: r, rc: rc) }
            }
        }
        .padding(20)
        .background(rc.bg.color, in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(rc.primary.color(0.3), lineWidth: 1))
        .padding(.bottom, 22)
        .environment(\.colorScheme, rc.light ? .light : .dark)
    }
}

/// The fill each project showed last time, so new light rises from there (shownPct in rewards.js).
@MainActor private var SHOWN_PCT: [String: Double] = [:]

private struct ProjectCard: View {
    var pj: JSON
    var shop: JSON
    var region: JSON
    var rc: RegionColors
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State var from: Double? = nil
    @State var busy = false

    var body: some View {
        let done = pj["done"].on
        let bal = shop.at("embers.balance").i
        let perHour = shop.at("embers.per_hour").n
        let left = pj["left"].i
        let steps = (model.rules.at("shop.fund_steps").list.map(\.i).isEmpty ? [100, 500] : model.rules.at("shop.fund_steps").list.map(\.i)).filter { $0 < left && $0 <= bal }
        let rest = left <= bal ? left : 0
        let all = rest == 0 && bal > 0 && !steps.contains(bal) ? bal : 0
        let sizeDots = ["small": 1, "medium": 2, "large": 3][pj["size"].str] ?? 1
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    HStack(spacing: 2) { ForEach(0..<sizeDots, id: \.self) { _ in Circle().fill(rc.text.color(0.5)).frame(width: 4, height: 4) } }
                    Text(model.t("rewards.sizes.\(pj["size"].str)")).font(.body(11.5)).foregroundStyle(rc.text.color(0.7))
                    if !done { Spacer(); HStack(spacing: 3) { EmberGem(size: 13); Text(grouped(pj["cost"].i)).monospacedDigit() }.font(.body(12, .semibold)).foregroundStyle(rc.text.color(0.85)) }
                }
                ProjectArt(p: pj, colors: rc, from: from).frame(width: 150)
            }
            .frame(width: 150)
            VStack(alignment: .leading, spacing: 8) {
                Text(pj["name"].str).font(.display(16)).foregroundStyle(rc.text.color)
                if done {
                    Text(pj["built"].str).font(.body(13)).foregroundStyle(rc.text.color(0.85))
                    HStack(spacing: 6) { Image(systemName: "checkmark.seal.fill"); Text(model.t("rewards.built_on", ["date": Fmt.shortDate(pj["built_day"].str)])) }
                        .font(.body(12.5, .semibold)).foregroundStyle(rc.primary.color)
                    if perHour > 0 { Text(model.t("rewards.hours_of_work", ["h": String(format: "%.1f", pj["cost"].n / perHour)])).font(.body(12)).foregroundStyle(rc.text.color(0.6)) }
                } else {
                    Text(pj["about"].str).font(.body(13)).foregroundStyle(rc.text.color(0.8)).fixedSize(horizontal: false, vertical: true)
                    Meter(value: pj["pct"].n / 100, color: Color(hex: "#F2A33A"))
                    Text(model.t("rewards.left", ["n": grouped(left)]) + (perHour > 0 ? " · \(model.t("rewards.price_hours", ["h": String(format: "%.1f", Double(left) / perHour)]))" : ""))
                        .font(.body(12.5)).foregroundStyle(rc.text.color(0.7))
                    FlowRow(spacing: 6) {
                        ForEach(steps, id: \.self) { n in fundButton(n, model.t("rewards.give", ["n": grouped(n)]), gold: false) }
                        if rest > 0 { fundButton(rest, model.t("rewards.give_rest", ["n": grouped(rest)]), gold: true) }
                        if all > 0 { fundButton(all, model.t("rewards.give_all", ["n": grouped(all)]), gold: false) }
                    }
                }
            }
        }
        .padding(14)
        .background(rc.text.color(0.04), in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(done ? rc.primary.color(0.5) : rc.text.color(0.12), lineWidth: 1))
        .onAppear {
            let id = pj["id"].str
            from = SHOWN_PCT[id]
            SHOWN_PCT[id] = pj["pct"].n
        }
    }

    private func fundButton(_ n: Int, _ label: String, gold: Bool) -> some View {
        Button { Task { await fund(n) } } label: { HStack(spacing: 5) { EmberGem(size: 14); Text(label) } }
            .arenaButton(gold ? .gold : .plain, .sm).disabled(busy).writes(model)
    }

    private func fund(_ n: Int) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        guard let r = await model.post("/api/shop/fund", ["id": pj["id"], "amount": .int(n)]) else { return }
        model.pageData["shop"] = r["shop"]
        SHOWN_PCT[pj["id"].str] = pj["pct"].n
        if r["built_now"].on {
            Sound.chime(.win, model.state)
            let region = r.at("shop.projects.regions").list.first { $0["id"].str == r.at("region.id").str } ?? r["region"]
            model.layer = .built(project: r["project"], region: region, actionID: r["action"]["id"].string)
        } else {
            model.toast(model.t("rewards.given_toast", ["n": grouped(r["amount"].i), "name": r["project"]["name"].str]), undo: r["action"]["id"].string)
        }
    }
}
