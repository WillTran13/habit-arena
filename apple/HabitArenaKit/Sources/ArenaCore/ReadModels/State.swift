// Ported from core/queries.py (get_current_app_state). Filled in phase 5.
import Foundation

extension Arena {
    public func currentAppState() throws -> JSON {
        try rebuildDatabase()
        return .null
    }

    /// The other read endpoints, for the parity tool.
    public func parityReads() throws -> JSON { [:] }
}
