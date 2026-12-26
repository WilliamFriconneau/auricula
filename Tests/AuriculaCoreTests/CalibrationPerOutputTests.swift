// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class CalibrationPerOutputTests: XCTestCase {
    private let a = DeviceKey(rawValue: "bt:a")
    private let b = DeviceKey(rawValue: "bt:b")

    private func store(global: Double) -> SettingsStore {
        var s = SettingsStore()
        s.global.calibratedMaxDB = global
        for key in [a, b] {
            s.noteSeen(key: key, name: key.rawValue, kind: .bluetooth)
            s.setHeadphone(key, true)
        }
        return s
    }

    /// The data as an earlier version writes it: no per-output value, no marker.
    private func asOldVersion(_ data: Data) throws -> Data {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["calibrationSplit"] = nil
        json["outputs"] = (json["outputs"] as? [[String: Any]])?.map { output -> [String: Any] in
            var o = output
            o["calibratedMaxDB"] = nil
            return o
        }
        return try JSONSerialization.data(withJSONObject: json)
    }

    func testMigrationKeepsEveryLimit() throws {
        var before = store(global: 108)
        before.calibrationSplit = nil
        // Written by hand: `encoded()` would recompute the global value.
        let old = try asOldVersion(JSONEncoder().encode(before))
        let after = SettingsStore.decoded(from: old)
        XCTAssertEqual(after.plan(for: a)?.calibratedMaxDB, 108)
        XCTAssertEqual(after.plan(for: b)?.calibratedMaxDB, 108)
    }

    func testTwoHeadphonesTwoValuesAndANewOneAt100() {
        var s = store(global: 100)
        XCTAssertNil(s.output(a)?.calibratedMaxDB)
        s.setCalibration(a, 112)
        XCTAssertEqual(s.plan(for: a)?.calibratedMaxDB, 112)
        XCTAssertEqual(s.plan(for: b)?.calibratedMaxDB, 100)
        let again = SettingsStore.decoded(from: try! s.encoded())
        XCTAssertEqual(again.plan(for: a)?.calibratedMaxDB, 112)
        XCTAssertEqual(again.plan(for: b)?.calibratedMaxDB, 100)
        XCTAssertNil(again.output(b)?.calibratedMaxDB)
    }

    /// The former global value is no longer a common setting: a headphone nobody adjusted stays
    /// at the 100 dB estimate, whatever that old value says.
    func testTheOldGlobalValueNoLongerReachesANewHeadphone() {
        var s = store(global: 108)
        let c = DeviceKey(rawValue: "bt:c")
        s.noteSeen(key: c, name: c.rawValue, kind: .bluetooth)
        s.setHeadphone(c, true)
        XCTAssertNil(s.output(c)?.calibratedMaxDB)
        XCTAssertEqual(s.plan(for: c)?.calibratedMaxDB, AudioSettings.defaultCalibration)
    }

    func testGoingBackNeverRaisesALimit() throws {
        var s = store(global: 100)
        s.setCalibration(a, 90)
        s.setCalibration(b, 115)
        let back = SettingsStore.decoded(from: try asOldVersion(s.encoded()))
        XCTAssertEqual(back.global.calibratedMaxDB, 115)
        XCTAssertEqual(back.plan(for: a)?.calibratedMaxDB, 115)
        XCTAssertEqual(back.plan(for: b)?.calibratedMaxDB, 115)
    }
}
