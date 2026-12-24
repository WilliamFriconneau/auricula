// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class KeyboardPermissionTests: XCTestCase {
    private func resolve(_ trusted: Bool, refused: Bool = false, on: Bool = false,
                         out: Bool = false) -> [Bool] {
        let r = KeyboardPermissionPolicy.resolve(trusted: trusted, refused: refused, optionOn: on, optedOut: out)
        return [r.optionOn, r.refused]
    }

    func testGivenPermissionTurnsTheKeysOn() {
        XCTAssertEqual(resolve(true), [true, false])
        XCTAssertEqual(resolve(true, refused: true), [true, false])
        XCTAssertEqual(PermissionPolicy.accessibility(trusted: true), .granted)
    }

    func testSwitchedOffByTheUserStaysOff() {
        XCTAssertEqual(resolve(true, out: true), [false, false])
    }

    func testRefusedPermissionLeavesTheKeysOff() {
        XCTAssertEqual(resolve(false), [false, false])
        XCTAssertEqual(resolve(false, refused: true), [false, true])
        XCTAssertEqual(PermissionPolicy.accessibility(trusted: false), .denied)
    }

    func testWithdrawnPermissionKeepsTheChoiceAndSaysSo() {
        XCTAssertEqual(resolve(false, on: true), [true, true])
    }

    func testOlderSettingsHaveNotOptedOut() throws {
        let old = try JSONDecoder().decode(AudioSettings.self, from: Data("{}".utf8))
        XCTAssertFalse(old.keyboardOptedOut)
        XCTAssertFalse(old.permissionsIntroShown)
    }
}
