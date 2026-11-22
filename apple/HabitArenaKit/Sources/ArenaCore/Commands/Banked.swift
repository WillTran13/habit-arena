// Ported from core/banked.py at commit a39408a: a Shipped win becomes one line in Banked.md
// (your Obsidian vault, or the data folder when no vault is set), under one of 4 sections.

import Foundation

let BANKED_SECTIONS = ["data", "school", "social", "life"]

extension Arena {
    /// append_to_banked_md(): the line goes right under its section header.
    func appendToBanked(_ path: String, _ section: String, _ line: String, timestamp: String? = nil) throws -> Bool {
        let sec = BANKED_SECTIONS.contains(section.lowercased()) ? section.lowercased() : "life"
        let target = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        let stamp = timestamp ?? nowLocal().strftimeMinutes
        let entry = "- \(stamp) \(pyStrip(line))"
        if !FileManager.default.fileExists(atPath: target.path) {
            try Data("# Banked\n\n## data\n\n## school\n\n## social\n\n## life\n".utf8).write(to: target)
        }
        let content = String(decoding: try Data(contentsOf: target), as: UTF8.self)
        let header = "## \(sec)"
        let updated: String
        if let r = content.range(of: header, options: .literal) {
            // Python: content.split(header, 1), then drop the rest of the header line.
            let before = String(content[..<r.lowerBound])
            let after = String(content[r.upperBound...])
            let rest = after.firstIndex(of: "\n").map { String(after[after.index(after: $0)...]) } ?? ""
            updated = before + header + "\n" + entry + "\n" + pyLStrip(rest)
        } else {
            updated = pyRStrip(content) + "\n\n\(header)\n\(entry)\n"
        }
        try Data(updated.utf8).write(to: target)
        return true
    }

    /// export_match_to_banked(): only a Shipped outcome is written.
    func exportMatchToBanked(path: String?, champion: String, section: String, outcome: String, note: String, lp: Int) throws -> Bool {
        if outcome.lowercased() != "shipped" { return false }
        let file = (path?.isEmpty ?? true) ? folders.data.appendingPathComponent("Banked.md").path : path!
        let desc = pyStrip(note).isEmpty ? "Shipped work session" : pyStrip(note)
        return try appendToBanked(file, section, "\(champion): \(desc) (+\(lp) LP)")
    }
}
