// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class VolumeGestureTests: XCTestCase {
    func testUpIsLouderWhateverTheScrollingDirectionPreference() {
        XCTAssertGreaterThan(ScrollVolumePolicy.delta(deltaY: 10, precise: true, inverted: false, momentum: false), 0)
        XCTAssertGreaterThan(ScrollVolumePolicy.delta(deltaY: -10, precise: true, inverted: true, momentum: false), 0)
        XCTAssertLessThan(ScrollVolumePolicy.delta(deltaY: -1, precise: false, inverted: false, momentum: false), 0)
    }

    func testMomentumIsIgnored() {
        XCTAssertEqual(ScrollVolumePolicy.delta(deltaY: 40, precise: true, inverted: false, momentum: true), 0)
    }

    func testOneMouseNotchIsBounded() {
        XCTAssertEqual(ScrollVolumePolicy.delta(deltaY: 0.1, precise: false, inverted: false, momentum: false), 1.0 / 32)
        XCTAssertEqual(ScrollVolumePolicy.delta(deltaY: 30, precise: false, inverted: false, momentum: false), 4.0 / 32)
    }

    func testShiftInvertsTheSoundOption() {
        XCTAssertTrue(VolumeFeedbackPolicy.plays(optionOn: true, shift: false))
        XCTAssertFalse(VolumeFeedbackPolicy.plays(optionOn: false, shift: false))
        XCTAssertFalse(VolumeFeedbackPolicy.plays(optionOn: true, shift: true))
        XCTAssertTrue(VolumeFeedbackPolicy.plays(optionOn: false, shift: true))
    }

    func testScrollOnIconIsOnForExistingSettings() throws {
        let old = try JSONDecoder().decode(AudioSettings.self, from: Data("{}".utf8))
        XCTAssertTrue(old.scrollOnIcon)
    }
}
