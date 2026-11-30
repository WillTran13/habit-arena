// A Champion's horizon (November 30, 2026): an optional Target End Date on a Champion.
// Ported from core/horizon.py. The horizon runs from the day the Champion was created to its
// end date, both days counted ("campaign" already names the season stories, Content/Campaign.swift).
// The rank lines for a Champion with a horizon are in Scoring.swift.

import Foundation

/// parse_end_date(): a Target End Date ('YYYY-MM-DD'); anything else (empty, a time, words) is no date.
func parseEndDate(_ v: JSON?) -> LocalDay? {
    guard let v, !v.isNull else { return nil }
    let t = pyStrip(pyStr(v))
    guard t.utf8.count == 10 else { return nil }
    return LocalDay(iso: t)
}

/// _end_date(): a Target End Date as 'YYYY-MM-DD', or '' for none.
func cleanEndDate(_ v: JSON?) -> String { parseEndDate(v)?.iso ?? "" }

/// horizon_days(): days in a horizon, its first and last day both counted; at least 1.
func horizonDays(_ start: LocalDay, _ end: LocalDay) -> Int { max(1, end.days - start.days + 1) }

extension Arena {
    /// created_day(): the habit day a Champion was created on.
    func createdDay(_ createdAt: JSON) -> LocalDay? { parseLocal(createdAt).map(logicalDayOf) }

    /// horizon_info(): the horizon as the screens show it, or null for a Champion with no end date.
    func horizonInfo(_ createdAt: JSON, _ endDate: JSON, today: LocalDay) -> JSON {
        guard let end = parseEndDate(endDate), let start = createdDay(createdAt) else { return .null }
        return ["start": .string(start.iso), "end": .string(end.iso), "days": .int(horizonDays(start, end)),
                "days_left": .int(max(0, end.days - today.days)), "over": .bool(today > end)]
    }

    /// _clean_end_date() in server.py: '' clears it; otherwise a real date on or after the first day.
    func validEndDate(_ v: JSON, start: LocalDay?) throws -> String {
        if v.isNull || pyStrip(pyStr(v)).isEmpty { return "" }
        guard let end = parseEndDate(v) else { throw APIError("Pick a date for the Target End Date.", code: "bad_end_date") }
        if let start, end < start {
            throw APIError("The Target End Date must be on or after the day the Champion started.", code: "end_before_start")
        }
        return end.iso
    }
}
