// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

/// The explicit-input rule: a choice the user made themselves is never undone in silence.
final class ExplicitInputTests: XCTestCase {
    let bt = InputDeviceInfo(id: 9, uid: "bt-headset", name: "Headset", transport: .bluetooth)
    let builtIn = InputDeviceInfo(id: 2, uid: "BuiltInMicrophoneDevice", name: "MacBook Microphone", transport: .builtIn)
    let usb = InputDeviceInfo(id: 5, uid: "usb-placeholder", name: "USB Mic", transport: .usb)

    func testAutomaticBlockingStillMoves() {
        var s = SettingsStore()
        s.global.blockHeadsetMic = true
        XCTAssertEqual(MicPolicy.decide(current: bt, inputs: [bt, builtIn], settings: s), .move(to: builtIn))
        // Blocker off: nothing to do.
        s.global.blockHeadsetMic = false
        XCTAssertEqual(MicPolicy.decide(current: bt, inputs: [bt, builtIn], settings: s), .leave)
        // Not a headset microphone: nothing to do.
        XCTAssertEqual(MicPolicy.decide(current: builtIn, inputs: [bt, builtIn], settings: s), .leave)
    }

    func testExplicitHeadsetMicWinsOverBlocker() {
        var s = SettingsStore()
        s.global.blockHeadsetMic = true
        s.global.explicitInputUID = bt.uid
        // The user chose the headset microphone themselves: the blocker says it, and does nothing.
        XCTAssertEqual(MicPolicy.decide(current: bt, inputs: [bt, builtIn], settings: s), .conflict)
        XCTAssertTrue(MicPolicy.isExplicitChoice(bt, settings: s))
    }

    func testExplicitOtherInputIsLeftAlone() {
        var s = SettingsStore()
        s.global.blockHeadsetMic = true
        s.global.explicitInputUID = usb.uid
        // The current input is the explicit choice, and not a headset microphone: no conflict.
        XCTAssertEqual(MicPolicy.decide(current: usb, inputs: [bt, usb, builtIn], settings: s), .leave)
        // If the system moved back to the headset on its own, the blocker still acts,
        // and prefers the input the user chose.
        XCTAssertEqual(MicPolicy.decide(current: bt, inputs: [bt, usb, builtIn], settings: s), .move(to: usb))
    }

    func testStaleExplicitChoiceDoesNotBlock() {
        var s = SettingsStore()
        s.global.blockHeadsetMic = true
        s.global.explicitInputUID = "a-device-that-is-gone"
        XCTAssertEqual(MicPolicy.decide(current: bt, inputs: [bt, builtIn], settings: s), .move(to: builtIn))
    }

    func testNewSettingsDecodeFromOldData() throws {
        // Data written by 0.1.5, which did not know the new fields.
        let old = #"{"schema":2,"global":{"blockHeadsetMic":true,"calibratedMaxDB":102,"useVolumeCap":true,"defaultTargetDB":82},"outputs":[],"declined":[]}"#
        let s = SettingsStore.decoded(from: Data(old.utf8))
        XCTAssertEqual(s.schema, SettingsStore.currentSchema)
        XCTAssertTrue(s.global.blockHeadsetMic)
        XCTAssertEqual(s.global.calibratedMaxDB, 102)
        XCTAssertNil(s.global.explicitInputUID)
        XCTAssertFalse(s.global.keyboardControlForDisplays)
        XCTAssertFalse(s.global.appleSoundHintShown)

        // Round trip keeps the new fields.
        var s2 = SettingsStore()
        s2.global.explicitInputUID = "bt-headset"
        s2.global.keyboardControlForDisplays = true
        s2.global.appleSoundHintShown = true
        let data = try JSONEncoder().encode(s2)
        let back = try JSONDecoder().decode(SettingsStore.self, from: data)
        XCTAssertEqual(back.global.explicitInputUID, "bt-headset")
        XCTAssertTrue(back.global.keyboardControlForDisplays)
        XCTAssertTrue(back.global.appleSoundHintShown)
    }
}
