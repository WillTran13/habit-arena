// The order recorded pieces play in (the Weeping Sanctum's music and prayer: docs/SANCTUM_SOUND.md).

import Foundation

/// Which recorded piece plays next.
/// - `inTurn`: as listed, over and over (the prayer: Will's favorite take first, then the other).
/// - `shuffled`: every piece once, in an order drawn from the seed, before any plays again; never the
///   same piece twice in a row, across rounds too (the music: the takes rotate equally).
public struct PieceDeck: Sendable {
    public enum Order: String, Sendable { case inTurn = "in turn", shuffled }

    public let count: Int
    public let order: Order
    private var dice: Dice
    private var round: [Int] = []
    private var turn = 0
    private var last: Int?

    public init(count: Int, order: Order, seed: UInt64) {
        self.count = max(0, count)
        self.order = order
        dice = Dice(seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x51A7)
    }

    /// The next piece (0 ..< count). With no pieces, 0.
    public mutating func next() -> Int {
        guard count > 1 else { return 0 }
        switch order {
        case .inTurn:
            defer { turn += 1 }
            return turn % count
        case .shuffled:
            if round.isEmpty {
                var r = Array(0..<count)
                for i in stride(from: r.count - 1, to: 0, by: -1) { r.swapAt(i, dice.int(0, i)) }
                // A new round never begins with the piece that just ended.
                if r[0] == last { r.swapAt(0, r.count - 1) }
                round = r
            }
            let k = round.removeFirst()
            last = k
            return k
        }
    }
}

// Dice is internal to ArenaSound; PieceDeck is Sendable because it only holds values.
extension Dice: @unchecked Sendable {}
