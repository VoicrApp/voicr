import XCTest
@testable import Voicr_Desktop

final class LevelHistoryTests: XCTestCase {

    func testStartsFullOfZeros() {
        let history = LevelHistory(capacity: 4)
        XCTAssertEqual(history.samples, [0, 0, 0, 0])
    }

    func testAppendDropsOldestAndKeepsCapacity() {
        var history = LevelHistory(capacity: 3)
        history.append(0.1)
        history.append(0.2)
        history.append(0.3)
        history.append(0.4)
        XCTAssertEqual(history.samples, [0.2, 0.3, 0.4])
    }

    func testAppendClampsToUnitRange() {
        var history = LevelHistory(capacity: 2)
        history.append(-1)
        history.append(7)
        XCTAssertEqual(history.samples, [0, 1])
    }

    func testAppendTreatsNaNAsSilence() {
        var history = LevelHistory(capacity: 1)
        history.append(.nan)
        XCTAssertEqual(history.samples, [0])
    }

    func testResetZeroesEverySample() {
        var history = LevelHistory(capacity: 2)
        history.append(0.5)
        history.reset()
        XCTAssertEqual(history.samples, [0, 0])
    }

    func testDefaultCapacityIs24() {
        XCTAssertEqual(LevelHistory().samples.count, 24)
    }
}
