// Ported from core/proof.py (rank revamp, docs/RANK_REVAMP.md): a Champion's preset and
// what its skill tree proves for one season, so every rank on every page uses the same gates.

import Foundation

extension Arena {
    /// First day of a season and the last day that counts (its end, or today if sooner).
    func seasonWindow(_ skey: String, _ today: LocalDay) -> (LocalDay, LocalDay) {
        let start = seasonStart(forKey: skey) ?? seasonBounds(today).0
        let (_, end) = seasonBounds(start)
        return (start, min(end, today))
    }

    private func loggedDay(_ v: JSON) -> LocalDay? {
        guard v.truthy, let at = parseLocal(v) else { return nil }
        return logicalDayOf(at)
    }

    /// Branches and nodes done by `until`, and nodes finished from `start` on.
    func treeProof(_ cid: String, _ start: LocalDay, _ until: LocalDay) throws -> TreeProof {
        var branches: [String: [Bool]] = [:]
        var fresh = 0
        for r in try db.rows("SELECT branch_name, state, created_at, done_at FROM tree_nodes WHERE champion_id = ?", [.string(cid)]) {
            if let made = loggedDay(r.v("created_at")), made > until { continue }
            let doneDay = loggedDay(r.v("done_at"))
            let isDone = r.v("state").string == "done" && (doneDay == nil || doneDay! <= until)
            branches[r.v("branch_name").isNull ? "" : pyStr(r.v("branch_name")), default: []].append(isDone)
            if isDone, let d = doneDay, d >= start { fresh += 1 }
        }
        let total = branches.values.reduce(0) { $0 + $1.count }
        let done = branches.values.reduce(0) { $0 + $1.filter { $0 }.count }
        let finished = branches.values.filter { !$0.isEmpty && $0.allSatisfy { $0 } }.count
        return TreeProof(branchesTotal: branches.count, branchesDone: finished, nodesTotal: total, nodesDone: done,
                         freshNodes: fresh)
    }

    /// The Champion's rank preset as it was on `until` (Vitality: its own table).
    func presetAt(_ cid: String, _ until: LocalDay) throws -> String {
        guard let c = try db.row("SELECT is_vitality, rank_preset, end_date, created_at FROM champions WHERE id = ?",
                                 [.string(cid)]) else {
            return presetName(nil)
        }
        if c.v("is_vitality").truthy || cid == VITALITY_ID { return Arena.vitalityPreset }
        var value: JSON? = nil, endValue: JSON? = nil
        for r in try db.rows("""
            SELECT key, value, effective_at FROM champion_history WHERE champion_id = ?
            AND key IN ('rank_preset', 'end_date') ORDER BY id
            """, [.string(cid)]) {
            let d = loggedDay(r.v("effective_at"))
            if d == nil || d! <= until {
                if pyStr(r.v("key")) == "rank_preset" { value = r.v("value") } else { endValue = r.v("value") }
            }
        }
        let v = value ?? c.v("rank_preset")
        let base = presetName(v.isNull ? nil : pyStr(v))
        // A horizon (Horizon.swift): the preset's ladder scaled to the days from start to end.
        guard let end = parseEndDate(endValue ?? c.v("end_date")), let start = loggedDay(c.v("created_at")) else { return base }
        return presetName("\(base)@\(horizonDays(start, end))")
    }

    /// rank_progress() with the Champion's preset and its tree proof for that season.
    func seasonRank(_ cid: String, _ lp: Int, _ streak: Int?, _ skey: String, _ today: LocalDay? = nil) throws -> JSON {
        let t = today ?? logicalDayOf(nowLocal())
        var (start, until) = seasonWindow(skey, t)
        let preset = try presetAt(cid, until)
        if preset.contains("@") {
            // A horizon has no seasons: "a node finished this season" means since it started.
            if let row = try db.row("SELECT created_at FROM champions WHERE id = ?", [.string(cid)]),
               let first = loggedDay(row.v("created_at")) { start = first }
        }
        var proof: TreeProof? = nil
        if preset != Arena.vitalityPreset { proof = try treeProof(cid, start, until) }
        return rankProgress(lp, streak ?? 6, preset: preset, proof: proof)
    }
}
