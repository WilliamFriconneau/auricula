// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class LevelMenuTests: XCTestCase {
    func testAPresetIsListedOnce() {
        XCTAssertEqual(LevelMenu.groups(current: 80), [
            .init(category: .safe, levels: [75, 80]),
            .init(category: .loud, levels: [85, 90]),
            .init(category: .risky, levels: [95]),
        ])
    }

    func testAnotherLevelJoinsItsRiskGroupInOrder() {
        XCTAssertEqual(LevelMenu.groups(current: 82)[1].levels, [82, 85, 90])
        XCTAssertEqual(LevelMenu.groups(current: 60)[0].levels, [60, 75, 80])
        XCTAssertEqual(LevelMenu.groups(current: 100).last, .init(category: .risky, levels: [95, 100]))
    }

    /// Every level the slider can set has exactly one line to tick, in the right group.
    func testTheLevelInUseIsAlwaysListed() {
        for level in stride(from: AudioSettings.targetRange.lowerBound, through: AudioSettings.targetRange.upperBound, by: 0.5) {
            let shown = LevelMenu.selected(level)
            let holders = LevelMenu.groups(current: level).filter { $0.levels.contains(shown) }
            XCTAssertEqual(holders.map(\.category), [LimiterDisplay.riskCategory(targetDB: Double(shown))], "\(level)")
        }
    }

    func testWithoutALevelOnlyThePresetsAreListed() {
        XCTAssertEqual(LevelMenu.groups(current: nil).flatMap(\.levels), LevelMenu.presets)
    }

    func testPresetsAreFiveAndInRange() {
        XCTAssertEqual(LevelMenu.presets.count, 5)
        XCTAssertTrue(LevelMenu.presets.allSatisfy { AudioSettings.targetRange.contains(Double($0)) })
    }
}
