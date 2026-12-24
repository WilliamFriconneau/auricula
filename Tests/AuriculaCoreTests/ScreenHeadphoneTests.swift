// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class ScreenHeadphoneTests: XCTestCase {
    private let key = DeviceKey(rawValue: "screen")

    private func store(marked: Bool) -> SettingsStore {
        var s = SettingsStore()
        s.noteSeen(key: key, name: "Monitor", kind: .display)
        if marked { s.setScreenHeadphone(key, true) }
        return s
    }

    func testAnUnmarkedScreenIsNeverLimitedNorAskedAbout() {
        let s = store(marked: false)
        XCTAssertNil(s.plan(for: key))
        XCTAssertFalse(s.needsQuestion(key))
        XCTAssertEqual(s.state(for: key), .noLimit)
    }

    func testAMarkedScreenTakesTheSharedLimit() {
        let s = store(marked: true)
        XCTAssertEqual(s.plan(for: key)?.targetDB, s.global.defaultTargetDB)
        XCTAssertEqual(s.output(key)?.isLimited, true)
        XCTAssertFalse(s.canForget(key, current: nil))
    }

    func testAMarkedScreenNeverUsesTheMacVolume() {
        var s = store(marked: true)
        s.global.useVolumeCap = true
        XCTAssertEqual(s.plan(for: key)?.useVolumeCap, false)
        XCTAssertEqual(s.plan(for: key)?.screen, true)
    }

    /// A screen whose volume cannot be read counts as full volume: the strictest ceiling.
    func testAnUnreadableVolumeGivesTheStrictestCeiling() {
        let unread = LevelMath.limiterCeilingDBFS(targetDB: 80, calibratedMaxDB: 100, volumeDB: 0)
        for read in [-40.0, -20, -6, 0] {
            XCTAssertLessThanOrEqual(unread, LevelMath.limiterCeilingDBFS(targetDB: 80, calibratedMaxDB: 100, volumeDB: read))
        }
        XCTAssertLessThanOrEqual(unread, -20)
    }

    func testUnmarkingRemovesTheLimit() {
        var s = store(marked: true)
        s.setScreenHeadphone(key, false)
        XCTAssertNil(s.plan(for: key))
        XCTAssertEqual(s.declined, [])
    }

    func testAnotherMacCannotUnmarkWithoutAnAnswer() {
        let mine = store(marked: true)
        XCTAssertEqual(mine.output(key)!.isLooser(store(marked: false).output(key)!), true)
    }
}
