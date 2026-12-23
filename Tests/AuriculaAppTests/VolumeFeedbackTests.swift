// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
import AuriculaCore
@testable import AuriculaApp

final class VolumeFeedbackTests: XCTestCase {
    private final class Sound {
        var option = true
        var played = 0
    }

    @MainActor
    private func model(_ sound: Sound) -> AppModel {
        let m = AppModel.demo()
        m.store.global.scrollOnIcon = true
        m.feedback = VolumeFeedback(optionOn: { sound.option }, play: { sound.played += 1 }, delay: 0.01)
        return m
    }

    @MainActor
    private func wait() {
        let done = expectation(description: "sound delay")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { done.fulfill() }
        wait(for: [done], timeout: 2)
    }

    @MainActor
    func testTheOptionIsReadAtEveryChange() {
        let sound = Sound()
        let m = model(sound)
        m.scrollVolume(0.1)
        wait()
        XCTAssertEqual(sound.played, 1)
        sound.option = false
        m.scrollVolume(0.1)
        wait()
        XCTAssertEqual(sound.played, 1)
        sound.option = true
        m.scrollVolume(-0.1)
        wait()
        XCTAssertEqual(sound.played, 2)
    }

    @MainActor
    func testCloseChangesMakeOneSound() {
        let sound = Sound()
        let m = model(sound)
        for _ in 0..<5 { m.scrollVolume(0.02) }
        wait()
        XCTAssertEqual(sound.played, 1)
        XCTAssertEqual(m.panelVolume ?? 0, 0.65, accuracy: 0.0001)
    }

    @MainActor
    func testNoEffectWhenSwitchedOffOrNotAdjustable() {
        let sound = Sound()
        let m = model(sound)
        m.store.global.scrollOnIcon = false
        m.scrollVolume(0.1)
        XCTAssertEqual(m.panelVolume, 0.55)
        m.store.global.scrollOnIcon = true
        m.panelVolume = nil
        m.scrollVolume(0.1)
        wait()
        XCTAssertNil(m.panelVolume)
        XCTAssertEqual(sound.played, 0)
    }

    @MainActor
    func testScrollingUpEndsTheMute() {
        let sound = Sound()
        let m = model(sound)
        m.panelMuted = true
        m.scrollVolume(-0.1)
        wait()
        XCTAssertTrue(m.panelMuted)
        XCTAssertEqual(sound.played, 0)
        m.scrollVolume(0.1)
        wait()
        XCTAssertFalse(m.panelMuted)
        XCTAssertEqual(sound.played, 1)
    }
}
