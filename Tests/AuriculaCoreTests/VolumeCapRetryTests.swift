// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class VolumeCapRetryTests: XCTestCase {
    func testAVolumeStillAboveTheCapIsLoweredAgain() {
        var g = VolumeCapGovernor()
        XCTAssertEqual(g.decide(current: 1, cap: 0.3, now: 10), 0.3)
        XCTAssertNil(g.decide(current: 1, cap: 0.3, now: 10.1))
        XCTAssertEqual(g.decide(current: 1, cap: 0.3, now: 11.2), 0.3)
    }
}
