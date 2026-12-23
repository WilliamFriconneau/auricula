// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaApp
import AuriculaCore

final class LimiterStartCeilingTests: XCTestCase {
    func testUnknownVolumeGivesTheStrictestCeiling() {
        let plan = LimiterPlan(targetDB: 80, calibratedMaxDB: 100, useVolumeCap: false)
        let start = LimiterController.ceilingDBFS(for: plan, volumeDB: nil)
        XCTAssertEqual(start, -20)
        for volume: Double in [0, -3, -12, -40, -120, -.infinity] {
            XCTAssertLessThanOrEqual(start, LimiterController.ceilingDBFS(for: plan, volumeDB: volume))
        }
    }
}
