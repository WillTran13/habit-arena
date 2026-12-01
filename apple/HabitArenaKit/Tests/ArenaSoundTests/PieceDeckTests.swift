import XCTest
@testable import ArenaSound

/// The order of the Sanctum's recorded pieces (PieceDeck).
final class PieceDeckTests: XCTestCase {
    /// The prayer: Will's favorite first, then the other, in turn.
    func testInTurnPlaysTheListedOrder() {
        var d = PieceDeck(count: 2, order: .inTurn, seed: 9)
        XCTAssertEqual((0..<6).map { _ in d.next() }, [0, 1, 0, 1, 0, 1])
    }

    /// The music: each take once per round, every round, so they rotate equally.
    func testShuffledPlaysEachPieceOncePerRound() {
        var d = PieceDeck(count: 6, order: .shuffled, seed: 3)
        for round in 0..<10 {
            let r = (0..<6).map { _ in d.next() }
            XCTAssertEqual(Set(r), Set(0..<6), "round \(round)")
        }
    }

    /// Never the same take twice in a row, across rounds too, for many seeds.
    func testShuffledNeverRepeatsBackToBack() {
        for seed: UInt64 in 1...200 {
            var d = PieceDeck(count: 6, order: .shuffled, seed: seed)
            var last = -1
            for i in 0..<60 {
                let k = d.next()
                XCTAssertNotEqual(k, last, "seed \(seed), draw \(i)")
                last = k
            }
        }
    }

    /// The same seed gives the same order; other seeds give others (a new visit, a new order).
    func testTheSeedDecidesTheOrder() {
        func first(_ seed: UInt64) -> [Int] { var d = PieceDeck(count: 6, order: .shuffled, seed: seed); return (0..<12).map { _ in d.next() } }
        XCTAssertEqual(first(5), first(5))
        XCTAssertGreaterThan(Set((1...20).map { first($0) }).count, 10)
    }

    /// One piece, or none: always 0.
    func testOneOrNone() {
        var one = PieceDeck(count: 1, order: .shuffled, seed: 1), none = PieceDeck(count: 0, order: .inTurn, seed: 1)
        XCTAssertEqual((0..<3).map { _ in one.next() }, [0, 0, 0])
        XCTAssertEqual(none.next(), 0)
    }
}
