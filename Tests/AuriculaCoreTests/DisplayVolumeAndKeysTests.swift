// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class DisplayVolumeAndKeysTests: XCTestCase {
    // MARK: Route choice

    func testRoute() {
        // DDC/CI or nothing: no macOS volume and no lowering of the sound as a fallback.
        XCTAssertEqual(DisplayVolumePolicy.route(ddcResponds: true), .ddc)
        XCTAssertEqual(DisplayVolumePolicy.route(ddcResponds: false), .notAdjustable)
        XCTAssertFalse(DisplayVolumeRoute.notAdjustable.adjustable)
    }

    func testDisplayMatching() {
        let a = "10AC1234-0000-0000-0000-AAAAAAAAAAAA", b = "10AC1234-0000-0000-0000-BBBBBBBBBBBB"
        XCTAssertEqual(DisplayMatcher.index(audioUID: b, edidUUIDs: [a, b]), 1)
        XCTAssertEqual(DisplayMatcher.index(audioUID: a.lowercased() + "_2", edidUUIDs: [a, b]), 0)
        // Two identical screens: nothing is sent to either.
        XCTAssertNil(DisplayMatcher.index(audioUID: a, edidUUIDs: [a, a]))
        // No match, even with a single screen.
        XCTAssertNil(DisplayMatcher.index(audioUID: "other", edidUUIDs: [a]))
        XCTAssertNil(DisplayMatcher.index(audioUID: a, edidUUIDs: [nil]))
    }

    func testMuteValues() {
        XCTAssertEqual(DDC.Mute.on, 1)
        XCTAssertEqual(DDC.Mute.off, 2)
    }

    // MARK: Keyboard keys

    func testKeyEventDecoding() {
        // Key in bits 16-31, press state 0x0A / 0x0B in bits 8-15.
        func data1(_ key: MediaKey, _ state: UInt32) -> Int { Int(UInt32(key.rawValue) << 16 | state << 8) }
        XCTAssertEqual(MediaKeyPolicy.event(data1: data1(.soundUp, 0x0A)), .keyDown(.soundUp))
        XCTAssertEqual(MediaKeyPolicy.event(data1: data1(.soundDown, 0x0A)), .keyDown(.soundDown))
        XCTAssertEqual(MediaKeyPolicy.event(data1: data1(.mute, 0x0B)), .keyUp(.mute))
        // Other keys (brightness, etc.) are not ours.
        XCTAssertNil(MediaKeyPolicy.event(data1: Int(3 << 16 | 0x0A << 8)))
        // No press state: ignore.
        XCTAssertNil(MediaKeyPolicy.event(data1: Int(0 << 16 | 0x00 << 8)))
    }

    func testKeyInterceptionPolicy() {
        let down = MediaKeyEvent.keyDown(.soundUp)
        let up = MediaKeyEvent.keyUp(.soundUp)
        // Only a verified DDC display with the option on is controlled by the keys.
        XCTAssertTrue(MediaKeyPolicy.intercepts(down, route: .ddc, keyboardControlEnabled: true))
        XCTAssertFalse(MediaKeyPolicy.intercepts(down, route: .ddc, keyboardControlEnabled: false))
        XCTAssertFalse(MediaKeyPolicy.intercepts(down, route: .coreAudio, keyboardControlEnabled: true))
        XCTAssertFalse(MediaKeyPolicy.intercepts(down, route: .notAdjustable, keyboardControlEnabled: true))
        // Releases pass through: the system does not need them either, but swallowing only
        // presses keeps the behaviour predictable.
        XCTAssertFalse(MediaKeyPolicy.intercepts(up, route: .ddc, keyboardControlEnabled: true))
    }

    func testKeyActions() {
        XCTAssertEqual(MediaKeyPolicy.action(for: .keyDown(.soundUp)), .step(8))
        XCTAssertEqual(MediaKeyPolicy.action(for: .keyDown(.soundDown)), .step(-8))
        XCTAssertEqual(MediaKeyPolicy.action(for: .keyDown(.mute)), .toggleMute)
        XCTAssertNil(MediaKeyPolicy.action(for: .keyUp(.soundUp)))
    }
}
