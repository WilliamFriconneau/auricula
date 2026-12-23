// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
import AuriculaCore
@testable import AuriculaApp

final class KeyboardRouteTests: XCTestCase {
    @MainActor
    func testKeysGoBackToMacOSWhenTheOutputIsNoLongerAScreen() {
        let m = AppModel.demoDisplay(ddcResponds: true)
        m.store.global.keyboardControlForDisplays = true
        m.updateKeyboard()
        XCTAssertTrue(m.keyboard.intercepting)
        m.output = m.outputs.first
        m.useSystemVolume(m.output)
        XCTAssertFalse(m.keyboard.intercepting)
    }
}
