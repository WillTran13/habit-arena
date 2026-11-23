// Codex (static/js/views/codex.js): every rule with live numbers from config/rules.json, a
// search across chapters, and the changelog of rule changes you proposed.

import ArenaCore
import SwiftUI

struct CodexView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @Environment(\.snapshotting) private var snap
    @State var query = ""
    @FocusState private var searching: Bool

    var body: some View {
        let data = model.pageData["codex"] ?? .null
        let chapters = data["chapters"].list.filter { $0["id"].str != "changelog" }
        let currentID = model.pageData["codex_chapter"]?.string ?? chapters.first?["id"].str ?? ""
        let q = query.trimmingCharacters(in: .whitespaces)
        VStack(alignment: .leading, spacing: 0) {
            PageHead(title: model.t("codex.title"), sub: model.t("codex.subtitle"))
            if !data["chapters"].on {
                ProgressView()
            } else {
                HStack(alignment: .top, spacing: 34) {
                    nav(chapters, currentID, q).frame(width: 250)
                    VStack(alignment: .leading, spacing: 0) {
                        if !q.isEmpty {
                            results(chapters.filter { chapterText($0).localizedCaseInsensitiveContains(q) }, q)
                        } else if currentID == "changelog" {
                            changelog(data["changelog"].list)
                        } else if let c = chapters.first(where: { $0["id"].str == currentID }) ?? chapters.first {
                            chapter(c, chapters)
                        }
                    }
                    .frame(maxWidth: 720, alignment: .leading)
                }
            }
        }
        .task { await model.reloadPageData() }
    }

    private func open(_ id: String) {
        query = ""
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.25)) { model.pageData["codex_chapter"] = .string(id) }
    }

    private func nav(_ chapters: [JSON], _ current: String, _ q: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(p.faint.color)
                if snap {
                    Text(model.t("codex.search")).font(.body(13.5)).foregroundStyle(p.placeholder.color)
                    Spacer()
                } else {
                    TextField("", text: $query, prompt: Text(model.t("codex.search")).foregroundStyle(p.placeholder.color))
                        .textFieldStyle(.plain).font(.body(13.5)).foregroundStyle(p.ivory.color)
                        .focused($searching)
                        .onExitCommand { searching = false; FieldExit.leave() }
                }
                if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(p.faint.color) }
            }
            .padding(.horizontal, 10).frame(height: 36)
            .background(p.well.color, in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(searching ? p.gold.color : p.ivory.color(0.1), lineWidth: 1))
            .padding(.bottom, 10)
            ForEach(Array(chapters.enumerated()), id: \.offset) { i, c in
                navRow(String(i + 1), c["title"].str, on: q.isEmpty && current == c["id"].str) { open(c["id"].str) }
            }
            navRow("", model.t("codex.changelog"), on: q.isEmpty && current == "changelog", symbol: "note.text") { open("changelog") }
        }
    }

    private func navRow(_ n: String, _ title: String, on: Bool, symbol: String? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Group {
                    if let symbol { Image(systemName: symbol).font(.system(size: 11)) } else { Text(n).font(.body(12, .semibold)).monospacedDigit() }
                }
                .frame(width: 20).foregroundStyle(on ? p.goldHi.color : p.faint.color)
                Text(title).font(.body(13.5, on ? .semibold : .regular)).foregroundStyle(on ? p.ivory.color : p.slate.color).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background(on ? p.gold.color(0.1) : .clear, in: RoundedRectangle(cornerRadius: 3))
            .overlay(alignment: .leading) { if on { Rectangle().fill(p.gold.color).frame(width: 2) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.985))
    }

    private func chapterText(_ c: JSON) -> String {
        ([c["title"].str, c["one_line"].str] + c["how_it_works"].list.map(\.str) + c["numbers"].list.map { "\($0["item"].str) \($0["value"].str)" } + [c["example"].str])
            .joined(separator: " \n ")
    }

    /// The query marked in gold, like the web's <mark>.
    private func highlight(_ text: String, _ q: String) -> Text {
        guard !q.isEmpty else { return Text(text) }
        var out = Text(verbatim: "")
        var rest = Substring(text)
        while let r = rest.range(of: q, options: .caseInsensitive) {
            out = Text.join(out, Text(rest[rest.startIndex..<r.lowerBound]), Text(rest[r]).foregroundStyle(p.goldHi.color).fontWeight(.semibold))
            rest = rest[r.upperBound...]
        }
        return Text.join(out, Text(rest))
    }

    private func results(_ list: [JSON], _ q: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if list.isEmpty { Text(model.t("codex.no_results", ["q": q])).font(.body(14)).foregroundStyle(p.slate.color) }
            ForEach(Array(list.enumerated()), id: \.offset) { _, c in
                let lines = [c["one_line"].str] + c["how_it_works"].list.map(\.str)
                let line = lines.first { $0.localizedCaseInsensitiveContains(q) } ?? c["one_line"].str
                Button { open(c["id"].str) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            highlight(c["title"].str, q).font(.body(15, .semibold)).foregroundStyle(p.ivory.color)
                            highlight(line, q).font(.body(13.5)).foregroundStyle(p.slate.color).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(p.faint.color)
                    }
                    .padding(.vertical, 12).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle(depth: 0.99))
                Rectangle().fill(p.lineSoft).frame(height: 1)
            }
        }
    }

    private func chapter(_ c: JSON, _ all: [JSON]) -> some View {
        let byID = Dictionary(all.map { ($0["id"].str, $0) }, uniquingKeysWith: { a, _ in a })
        let i = all.firstIndex { $0["id"].str == c["id"].str } ?? 0
        let prev: JSON? = i > 0 ? all[i - 1] : nil
        let next: JSON? = i + 1 < all.count ? all[i + 1] : nil
        return VStack(alignment: .leading, spacing: 0) {
            Text(model.t("codex.chapter_of", ["n": i + 1, "total": all.count])).font(.body(12.5, .semibold)).foregroundStyle(p.gold.color)
            Text(c["title"].str).font(.display(30)).foregroundStyle(p.ivory.color).padding(.top, 6)
            Text(c["one_line"].str).font(.system(size: 17, design: .serif)).foregroundStyle(p.ivory.color(0.9)).padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
            let how = c["how_it_works"].list
            if !how.isEmpty {
                heading(model.t("codex.how"))
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(how.enumerated()), id: \.offset) { k, x in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(k + 1).").font(.body(13.5, .semibold)).monospacedDigit().foregroundStyle(p.gold.color).frame(width: 22, alignment: .trailing)
                            Text(x.str).font(.body(14.5)).foregroundStyle(p.ivory.color).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            let nums = c["numbers"].list
            if !nums.isEmpty {
                heading(model.t("codex.numbers"))
                VStack(spacing: 0) {
                    ForEach(Array(nums.enumerated()), id: \.offset) { _, n in
                        HStack {
                            Text(n["item"].str).foregroundStyle(p.slate.color)
                            Spacer()
                            Text(n["value"].str).fontWeight(.semibold).monospacedDigit().foregroundStyle(p.ivory.color)
                        }
                        .font(.body(14)).padding(.vertical, 8)
                        .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
                    }
                }
            }
            if c["example"].on {
                heading(model.t("codex.example"))
                HStack(spacing: 14) {
                    Rectangle().fill(p.gold.color).frame(width: 2)
                    Text(c["example"].str).font(.system(size: 15, design: .serif)).italic().foregroundStyle(p.ivory.color(0.9)).fixedSize(horizontal: false, vertical: true)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            let related = c["related"].list.map(\.str).filter { byID[$0] != nil }
            if !related.isEmpty {
                heading(model.t("codex.related"))
                FlowRow(spacing: 8) {
                    ForEach(related, id: \.self) { r in
                        Button { open(r) } label: { Chip(byID[r]?["title"].str ?? r, tone: .gold) }.buttonStyle(PressStyle())
                    }
                }
            }
            HStack(spacing: 14) {
                if let prev { turn(prev, next: false) } else { Spacer() }
                if let next { turn(next, next: true) } else { Spacer() }
            }
            .padding(.top, 34)
            Button { model.sheet = .propose(chapter: c["title"].str) } label: { HStack { Image(systemName: "square.and.pencil"); Text(model.t("codex.propose")) } }
                .arenaButton(.ghost, .sm).padding(.top, 22).writes(model)
        }
    }

    private func heading(_ t: String) -> some View {
        Text(t).font(.display(17)).foregroundStyle(p.goldHi.color).padding(.top, 28).padding(.bottom, 12)
    }

    private func turn(_ c: JSON, next: Bool) -> some View {
        Button { open(c["id"].str) } label: {
            VStack(alignment: next ? .trailing : .leading, spacing: 4) {
                HStack(spacing: 5) {
                    if !next { Image(systemName: "chevron.left") }
                    Text(next ? model.t("codex.next") : model.t("codex.prev"))
                    if next { Image(systemName: "chevron.right") }
                }
                .font(.body(12, .semibold)).foregroundStyle(p.gold.color)
                Text(c["title"].str).font(.body(14.5, .medium)).foregroundStyle(p.ivory.color).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: next ? .trailing : .leading)
            .padding(14)
            .background(p.lacquer.color(0.6), in: RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(p.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(depth: 0.985))
    }

    private func changelog(_ entries: [JSON]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.t("codex.changelog")).font(.display(30)).foregroundStyle(p.ivory.color)
            Text(model.t("codex.changelog_lead")).font(.system(size: 17, design: .serif)).foregroundStyle(p.ivory.color(0.9)).padding(.top, 10)
            if entries.isEmpty {
                Text(model.t("codex.changelog_empty")).font(.body(14)).foregroundStyle(p.slate.color).padding(.top, 16)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(entries.enumerated()), id: \.offset) { _, e in
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            Text(e["date"].on ? Fmt.shortDate(e["date"].str) : "").font(.body(12.5)).monospacedDigit().foregroundStyle(p.faint.color).frame(width: 76, alignment: .leading)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(e["rule_name"].str).font(.body(14, .semibold)).foregroundStyle(p.ivory.color)
                                if e["reason"].on { Text(e["reason"].str).font(.body(13.5)).foregroundStyle(p.slate.color) }
                            }
                        }
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .bottom) { Rectangle().fill(p.lineSoft).frame(height: 1) }
                    }
                }
                .padding(.top, 16)
            }
            Button { model.sheet = .propose(chapter: model.t("codex.title")) } label: { HStack { Image(systemName: "square.and.pencil"); Text(model.t("codex.propose")) } }
                .arenaButton(.plain, .sm).padding(.top, 30).writes(model)
        }
    }
}
