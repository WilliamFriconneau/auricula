// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
import AuriculaCore
@testable import AuriculaApp

@MainActor
final class LimiterNoVolumeTests: XCTestCase {
    /// An output that does not exist has no volume to set, like a device without volume control.
    func testCapIsNeverAnnouncedWithoutASettableVolume() {
        let limiter = LimiterController()
        var seen: [LimiterMode] = []
        limiter.onChange = { seen.append($0) }
        let device = AudioDevice(id: 0xFFFF_FF00, uid: "test-no-volume", name: "No volume", transport: 0,
                                 hasOutput: true, hasInput: false, demoKey: DeviceKey(rawValue: "test:no-volume"))
        limiter.update(device: device, plan: LimiterPlan(targetDB: 80, calibratedMaxDB: 100, useVolumeCap: true))
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        limiter.stopAll()
        XCTAssertFalse(seen.isEmpty)
        XCTAssertTrue(seen.allSatisfy { $0 == .unprotected(nil) }, "\(seen)")
    }
}
