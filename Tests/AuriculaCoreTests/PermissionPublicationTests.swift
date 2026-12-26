// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

/// The Permissions tab reads every permission once a second. A reading that gives the state
/// already shown must not be published again, or the window redraws for nothing.
final class PermissionPublicationTests: XCTestCase {
    func testReadingTheSamePermissionAgainPublishesNothing() {
        for state in [PermissionState.granted, .denied, .notAsked, .unreadable] {
            XCTAssertNil(PermissionPublication.changed(from: state, to: state), "\(state) was published again")
        }
    }

    func testTheFirstReadingAndARealChangeArePublished() {
        XCTAssertEqual(PermissionPublication.changed(from: nil, to: PermissionState.denied), .denied)
        XCTAssertEqual(PermissionPublication.changed(from: PermissionState.denied, to: .granted), .granted)
        XCTAssertEqual(PermissionPublication.changed(from: PermissionState.granted, to: .denied), .denied)
        XCTAssertEqual(PermissionPublication.changed(from: PermissionState.denied, to: .notAsked), .notAsked)
    }

    func testTheKeyboardStateFollowsTheSameRule() {
        // The three values the Permissions tab reads again every second: the option, whether
        // macOS refused it, and whether the keys are active.
        XCTAssertNil(PermissionPublication.changed(from: false, to: false))
        XCTAssertNil(PermissionPublication.changed(from: true, to: true))
        XCTAssertEqual(PermissionPublication.changed(from: false, to: true), true)
        XCTAssertEqual(PermissionPublication.changed(from: true, to: false), false)
    }
}
