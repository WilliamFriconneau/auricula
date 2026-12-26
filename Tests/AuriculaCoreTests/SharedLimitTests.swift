// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class SharedLimitTests: XCTestCase {
    private let a = DeviceKey(rawValue: "bt:a")
    private let b = DeviceKey(rawValue: "bt:b")
    private let c = DeviceKey(rawValue: "bt:c")

    private func store() -> SettingsStore {
        var s = SettingsStore()
        for key in [a, b, c] {
            s.noteSeen(key: key, name: "Placeholder Buds", kind: .bluetooth, now: Date(timeIntervalSince1970: 1_000))
            s.setHeadphone(key, true)
        }
        return s
    }

    /// Stored data as a version without the shared limit wrote it: values, no flags.
    private func former() throws -> Data {
        var s = store()
        s.setTarget(a, 75)
        s.setTarget(c, 85)
        for i in s.outputs.indices { s.outputs[i].ownTargetDB = nil }
        s.sharedLimitSplit = nil
        return try s.encoded()
    }

    func testSharedLimitMovesEveryOutputWithoutItsOwn() {
        var s = store()
        s.setTarget(a, 72)
        s.setSharedTarget(70)
        XCTAssertEqual(s.plan(for: a)?.targetDB, 72)
        XCTAssertEqual(s.plan(for: b)?.targetDB, 70)
        XCTAssertEqual(s.plan(for: c)?.targetDB, 70)
        s.useSharedTarget(a)
        XCTAssertEqual(s.plan(for: a)?.targetDB, 70)
    }

    func testOwnLimitSurvivesUnmarkingAndMarking() {
        var s = store()
        s.setTarget(a, 72)
        s.setHeadphone(a, false)
        s.setHeadphone(a, true)
        XCTAssertEqual(s.plan(for: a)?.targetDB, 72)
    }

    func testMigrationMovesNoLimit() throws {
        let s = SettingsStore.decoded(from: try former())
        XCTAssertEqual([a, b, c].map { s.plan(for: $0)?.targetDB }, [75, 80, 85])
        XCTAssertEqual([a, b, c].map { s.output($0)?.ownTargetDB == true }, [true, false, true])
        XCTAssertEqual(SettingsStore.decoded(from: try s.encoded()), s)
    }

    func testSharedLimitIsClamped() {
        var s = store()
        s.setSharedTarget(500)
        XCTAssertEqual(s.global.defaultTargetDB, AudioSettings.targetRange.upperBound)
    }
}
