// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class MoveAgainTests: XCTestCase {
    func testAChoiceMadeInTheMeantimeStays() {
        let headset = InputDeviceInfo(id: 1, uid: "headset", name: "Headset", transport: .bluetooth)
        let builtIn = InputDeviceInfo(id: 2, uid: "built-in", name: "Built-in", transport: .builtIn)
        var settings = SettingsStore()
        settings.global.blockHeadsetMic = true
        XCTAssertEqual(MicPolicy.moveAgain(from: 1, current: headset, inputs: [headset, builtIn],
                                           settings: settings), builtIn)
        settings.global.explicitInputUID = "headset"
        XCTAssertNil(MicPolicy.moveAgain(from: 1, current: headset, inputs: [headset, builtIn], settings: settings))
    }
}
