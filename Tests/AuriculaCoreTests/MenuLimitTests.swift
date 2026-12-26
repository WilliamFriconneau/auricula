// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

/// The limit switch under each output of the menu: it acts on that output alone. Marking a
/// headphone turns its own limit on, so the test starts from that state and moves one switch.
final class MenuLimitTests: XCTestCase {
    private let a = DeviceKey(rawValue: "bt:a")
    private let b = DeviceKey(rawValue: "bt:b")

    private func store() -> SettingsStore {
        var s = SettingsStore()
        for key in [a, b] {
            s.noteSeen(key: key, name: key.rawValue, kind: .bluetooth)
            s.setHeadphone(key, true)
        }
        s.setTarget(a, 70)
        s.setTarget(b, 85)
        return s
    }

    func testTurningOneSwitchOffLeavesTheOtherOutputAlone() {
        var s = store()
        XCTAssertEqual(s.plan(for: a)?.targetDB, 70)
        XCTAssertEqual(s.plan(for: b)?.targetDB, 85)

        s.setLimiter(b, false)

        XCTAssertNil(s.plan(for: b), "the output whose switch went off keeps no limit")
        XCTAssertEqual(s.plan(for: a)?.targetDB, 70, "the other output is untouched")
        XCTAssertEqual(s.output(a)?.limiterEnabled, true)
        XCTAssertEqual(s.output(b)?.limiterEnabled, false)
        XCTAssertEqual(s.output(b)?.targetDB, 85, "its value is kept for the next time")
    }

    func testTurningOneSwitchOnTouchesThatOutputOnly() {
        var s = store()
        s.setLimiter(a, false)
        s.setLimiter(b, false)

        s.setLimiter(a, true)

        XCTAssertEqual(s.plan(for: a)?.targetDB, 70)
        XCTAssertNil(s.plan(for: b))
    }

    func testEachSwitchSurvivesSaving() throws {
        var s = store()
        s.setLimiter(b, false)
        let read = SettingsStore.decoded(from: try s.encoded())
        XCTAssertEqual(read.plan(for: a)?.targetDB, 70)
        XCTAssertNil(read.plan(for: b))
    }
}
