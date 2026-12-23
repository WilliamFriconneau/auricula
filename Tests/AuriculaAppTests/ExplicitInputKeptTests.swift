// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
import AuriculaCore
@testable import AuriculaApp

final class ExplicitInputKeptTests: XCTestCase {
    @MainActor
    func testAChoiceSurvivesTheDeviceBeingAway() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "auricula.test.explicit"))
        defaults.removePersistentDomain(forName: "auricula.test.explicit")
        let m = AppModel(live: false, defaults: defaults)
        m.store.global.explicitInputUID = "unplugged-microphone"
        m.refreshDevices()
        XCTAssertEqual(m.store.global.explicitInputUID, "unplugged-microphone")
    }
}
