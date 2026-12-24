// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class KeyboardPermissionTests: XCTestCase {
    private func resolve(_ trusted: Bool, _ refused: Bool, _ on: Bool) -> [Bool] {
        let r = KeyboardPermissionPolicy.resolve(trusted: trusted, refused: refused, optionOn: on)
        return [r.optionOn, r.refused]
    }

    func testPermissionGivenAfterARefusalSwitchesTheOptionOn() {
        XCTAssertEqual(resolve(true, true, false), [true, false])
    }

    func testPermissionAloneSwitchesNothingOn() {
        XCTAssertEqual(resolve(true, false, false), [false, false])
    }

    func testWithdrawnPermissionKeepsTheChoiceAndSaysSo() {
        XCTAssertEqual(resolve(false, false, true), [true, true])
    }

    func testNothingAskedNothingSaidWithoutPermission() {
        XCTAssertEqual(resolve(false, false, false), [false, false])
    }
}
