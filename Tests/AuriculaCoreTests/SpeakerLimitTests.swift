// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class SpeakerLimitTests: XCTestCase {
    private let key = DeviceKey(rawValue: "test:output")

    private func store(_ kind: OutputTransport, name: String = "Speaker") -> SettingsStore {
        var s = SettingsStore()
        s.noteSeen(key: key, name: name, kind: kind)
        return s
    }

    func testOffByDefaultForEveryKind() {
        for kind in [OutputTransport.builtIn, .bluetooth, .usb, .display, .virtual, .network, .unknown] {
            XCTAssertNil(store(kind).plan(for: key), "\(kind)")
        }
    }

    func testLimitIsAShareOfTheVolumeWithoutCalibration() {
        var s = store(.builtIn, name: "MacBook Pro Speakers")
        s.setSpeakerLimit(key, true)
        XCTAssertEqual(s.plan(for: key)?.speakerScalar, 0.6)
        XCTAssertEqual(s.plan(for: key)?.useVolumeCap, true)
        s.setSpeakerPercent(key, 45)
        s.global.calibratedMaxDB = 120
        XCTAssertEqual(s.plan(for: key)?.speakerScalar, 0.45)
        s.setSpeakerPercent(key, 0)
        XCTAssertEqual(s.output(key)?.speakerPercent, 10)
        s.setSpeakerLimit(key, false)
        XCTAssertNil(s.plan(for: key))
    }

    /// A speaker is limited as a share of its own volume: no dB of the person's calibration
    /// reaches it, whatever the old global value says.
    func testSpeakerTakesNoDecibelOfTheCalibration() {
        var s = store(.builtIn, name: "MacBook Pro Speakers")
        s.setSpeakerLimit(key, true)
        s.global.calibratedMaxDB = 96
        XCTAssertEqual(s.plan(for: key)?.calibratedMaxDB, AudioSettings.defaultCalibration)
    }

    func testScreenTakesNoSpeakerLimit() {
        var s = store(.display)
        s.setSpeakerLimit(key, true)
        XCTAssertNil(s.plan(for: key))
    }

    func testHeadphoneKeepsItsOwnLimiter() {
        var s = store(.bluetooth)
        s.setSpeakerLimit(key, true)
        s.setHeadphone(key, true)
        XCTAssertNil(s.plan(for: key)?.speakerScalar)
        XCTAssertNotNil(s.plan(for: key))
        s.setLimiter(key, false)
        XCTAssertNil(s.plan(for: key))
    }

    func testDataWithoutTheNewFieldsStillDecodesUnchanged() throws {
        var s = store(.bluetooth)
        s.setHeadphone(key, true)
        let data = try s.encoded()
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("speaker"))
        XCTAssertEqual(SettingsStore.decoded(from: data), s)
    }

    func testLimitSurvivesEncoding() throws {
        var s = store(.builtIn)
        s.setSpeakerLimit(key, true)
        s.setSpeakerPercent(key, 30)
        XCTAssertEqual(SettingsStore.decoded(from: try s.encoded()).output(key)?.speakerPercent, 30)
    }
}
