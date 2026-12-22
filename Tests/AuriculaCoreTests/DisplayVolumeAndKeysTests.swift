// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class DisplayVolumeAndKeysTests: XCTestCase {
    // MARK: Route choice

    func testRouteOrder() {
        // The monitor's own control always wins.
        XCTAssertEqual(DisplayVolumePolicy.route(ddcResponds: true, coreAudioVolumeSettable: true,
                                                 softwareGainAvailable: true), .ddc)
        // Then a volume macOS can set.
        XCTAssertEqual(DisplayVolumePolicy.route(ddcResponds: false, coreAudioVolumeSettable: true,
                                                 softwareGainAvailable: true), .coreAudio)
        // Then the software gain.
        XCTAssertEqual(DisplayVolumePolicy.route(ddcResponds: false, coreAudioVolumeSettable: false,
                                                 softwareGainAvailable: true), .software)
        // Nothing works: the interface must not show a dead slider.
        XCTAssertEqual(DisplayVolumePolicy.route(ddcResponds: false, coreAudioVolumeSettable: false,
                                                 softwareGainAvailable: false), .notAdjustable)
        XCTAssertFalse(DisplayVolumeRoute.notAdjustable.adjustable)
        XCTAssertTrue(DisplayVolumeRoute.software.adjustable)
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
        XCTAssertFalse(MediaKeyPolicy.intercepts(down, route: .software, keyboardControlEnabled: true))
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
