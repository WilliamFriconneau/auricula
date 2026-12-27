// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
import AuriculaCore
@testable import AuriculaApp

final class VolumeHUDTests: XCTestCase {
    @MainActor
    private func settle(_ m: AppModel) async {
        m.ddcWorkQueue.sync {}
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        m.ddcWorkQueue.sync {}
    }

    @MainActor
    func testTheKeysSwallowedForAScreenShowTheHUDAtTheNewVolume() async throws {
        let m = AppModel.demoDisplay(ddcResponds: true)
        XCTAssertNil(m.volumeHUD)
        m.applyMediaKey(.step(1))
        await settle(m)
        let hud = try XCTUnwrap(m.volumeHUD)
        XCTAssertEqual(hud.fraction, 0.37 + 1.0 / 16, accuracy: 0.0001)
        XCTAssertEqual(hud.symbol, "speaker.wave.2.fill")
        XCTAssertFalse(hud.muted)
    }

    @MainActor
    func testTheMuteKeyShowsTheMutedHUDAndUnmutingShowsTheLevelAgain() {
        let m = AppModel.demoDisplay(ddcResponds: true)
        m.applyMediaKey(.toggleMute)
        XCTAssertEqual(m.volumeHUD?.symbol, "speaker.slash.fill")
        XCTAssertEqual(m.volumeHUD?.fraction, 0)
        XCTAssertTrue(m.volumeHUD?.muted ?? false)
        m.applyMediaKey(.toggleMute)
        XCTAssertEqual(m.volumeHUD?.symbol, "speaker.wave.2.fill")
        XCTAssertFalse(m.volumeHUD?.muted ?? true)
        XCTAssertEqual(m.volumeHUD?.fraction ?? 0, 0.37, accuracy: 0.0001)
    }

    @MainActor
    func testScrollingTheIconShowsTheHUDAndAtTheEndsToo() {
        let m = AppModel.demoSpeakers()
        m.store.global.scrollOnIcon = true
        m.scrollVolume(0.1)
        XCTAssertEqual(m.volumeHUD?.fraction ?? 0, 0.8, accuracy: 0.0001)
        XCTAssertEqual(m.volumeHUD?.symbol, "speaker.wave.3.fill")
        m.scrollVolume(1)
        XCTAssertEqual(m.volumeHUD?.fraction, 1)
        m.scrollVolume(0.1)
        XCTAssertEqual(m.volumeHUD?.fraction, 1, "the HUD still says the volume is at its maximum")
    }

    @MainActor
    func testThePanelSliderDoesNotShowTheHUD() {
        let m = AppModel.demoSpeakers()
        m.setPanelVolume(0.42)
        XCTAssertNil(m.volumeHUD, "the panel is already showing its own slider")
    }

    @MainActor
    func testTheMenuBarImageSlotHasAFixedWidth() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Sources/AuriculaApp/SoundPanel.swift"),
                                encoding: .utf8)
        XCTAssertTrue(source.contains("NSImage(size: NSSize(width: width, height: height)"),
                      "the menu bar image keeps its natural width, so the icon moves between symbols")
        XCTAssertTrue(source.contains("let width = CGFloat(BarIconPolicy.slotWidth)"))
        XCTAssertGreaterThanOrEqual(BarIconPolicy.slotWidth, 24,
                                    "the slot is narrower than the widest menu bar symbol")
    }
}
