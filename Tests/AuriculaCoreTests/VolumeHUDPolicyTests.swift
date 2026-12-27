// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class VolumeHUDPolicyTests: XCTestCase {
    func testFractionIsClampedAndMutedIsEmpty() {
        XCTAssertEqual(VolumeHUDPolicy.fraction(volume: nil, muted: false), 0)
        XCTAssertEqual(VolumeHUDPolicy.fraction(volume: -1, muted: false), 0)
        XCTAssertEqual(VolumeHUDPolicy.fraction(volume: 0.55, muted: false), 0.55, accuracy: 0.0001)
        XCTAssertEqual(VolumeHUDPolicy.fraction(volume: 2, muted: false), 1)
        XCTAssertEqual(VolumeHUDPolicy.fraction(volume: 0.55, muted: true), 0)
        XCTAssertEqual(VolumeHUDPolicy.fraction(volume: .nan, muted: false), 0)
    }

    func testTheBarHasSixteenStepsLikeTheSystemHUD() {
        XCTAssertEqual(VolumeHUDPolicy.segments, 16)
        XCTAssertEqual(VolumeHUDPolicy.filledSegments(volume: 0, muted: false), 0)
        XCTAssertEqual(VolumeHUDPolicy.filledSegments(volume: 0.0625, muted: false), 1)
        XCTAssertEqual(VolumeHUDPolicy.filledSegments(volume: 0.125, muted: false), 2)
        XCTAssertEqual(VolumeHUDPolicy.filledSegments(volume: 0.5, muted: false), 8)
        XCTAssertEqual(VolumeHUDPolicy.filledSegments(volume: 1, muted: false), 16)
        XCTAssertEqual(VolumeHUDPolicy.filledSegments(volume: 0.8, muted: true), 0)
    }

    func testTheHUDStaysVisibleLikeTheSystemOne() {
        XCTAssertGreaterThanOrEqual(VolumeHUDPolicy.hold, 1)
        XCTAssertGreaterThan(VolumeHUDPolicy.fade, 0)
    }
}
