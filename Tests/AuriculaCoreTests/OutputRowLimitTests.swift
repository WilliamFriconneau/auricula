// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class OutputRowLimitTests: XCTestCase {
    private func output(_ kind: OutputTransport, headphone: Bool = false, limiter: Bool = false) -> KnownOutput {
        KnownOutput(key: DeviceKey(rawValue: "x"), name: "Placeholder", kind: kind,
                    isHeadphone: headphone, limiterEnabled: limiter, targetDB: 75)
    }

    private func row(_ o: KnownOutput?, settable: Bool = true, applied: Bool = true) -> OutputRowLimit {
        OutputRowLimit.of(o, volumeSettable: settable, applied: applied)
    }

    func testHeadphone() {
        XCTAssertEqual(row(output(.bluetooth, headphone: true)), .off)
        XCTAssertEqual(row(output(.bluetooth, headphone: true, limiter: true)), .headphone(targetDB: 75))
        XCTAssertEqual(row(output(.bluetooth, headphone: true, limiter: true), applied: false), .notApplied)
    }

    func testSpeaker() {
        var o = output(.usb)
        XCTAssertEqual(row(o), .off)
        o.speakerLimitOn = true
        XCTAssertEqual(row(o), .speaker(percent: KnownOutput.defaultSpeakerPercent))
        XCTAssertEqual(row(o, settable: false), .impossible(screen: false))
    }

    func testScreenAndUnknownHaveNoSwitch() {
        XCTAssertEqual(row(output(.display)), .impossible(screen: true))
        XCTAssertNil(row(output(.display)).isOn)
        XCTAssertEqual(row(nil), .unknown)
        XCTAssertNil(row(nil).isOn)
    }
}
