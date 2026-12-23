// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class LoudestChannelTests: XCTestCase {
    func testTheLoudestChannelCounts() {
        XCTAssertEqual(LevelMath.loudestVolumeDB([-30, -6]), -6)
        XCTAssertNil(LevelMath.loudestVolumeDB([-30, nil]))
        XCTAssertNil(LevelMath.loudestVolumeDB([]))
    }
}
