import XCTest
@testable import ArenaVoices

/// AudioKit is in place for the break music's second iteration: its instruments render offline,
/// as the break music needs, and the ones without breath noise give the same samples each time.
final class ArenaVoicesTests: XCTestCase {
    func testThePhysicalModelsRenderOffline() {
        for model in ArenaVoices.Model.allCases {
            let a = ArenaVoices.render(model, note: 60, seconds: 1.5)
            XCTAssertGreaterThan(Double(a.samples.count), a.rate * 1.4, "\(model): too short")
            XCTAssertTrue(a.samples.allSatisfy(\.isFinite), "\(model): not finite")
            let peak = a.samples.map(abs).max() ?? 0
            XCTAssertGreaterThan(peak, 0.001, "\(model): silent")
            XCTAssertLessThan(peak, 1, "\(model): clips")
        }
        for model in [ArenaVoices.Model.rhodes, .tubularBells, .mandolin] {
            XCTAssertEqual(ArenaVoices.render(model, note: 64, seconds: 0.5).samples,
                           ArenaVoices.render(model, note: 64, seconds: 0.5).samples, "\(model): not repeatable")
        }
    }

    func testTheSynthPlaysAChord() {
        let a = ArenaVoices.synthChord([60, 64, 67], seconds: 1)
        let peak = a.samples.map(abs).max() ?? 0
        XCTAssertTrue(a.samples.allSatisfy(\.isFinite))
        XCTAssertGreaterThan(peak, 0.001)
        XCTAssertLessThan(peak, 1)
    }
}
