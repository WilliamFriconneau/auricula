// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
import AuriculaCore
@testable import AuriculaApp

final class ScreenKeyStepTests: XCTestCase {
    /// Lets the DDC queue finish, then the reply it posted to the main queue, then the write.
    @MainActor
    private func settle(_ m: AppModel) async {
        m.ddcWorkQueue.sync {}
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        m.ddcWorkQueue.sync {}
    }

    @MainActor
    private func model(screenAt current: UInt16) throws -> (AppModel, DemoDDCVolume) {
        let m = AppModel.demoDisplay(ddcResponds: true)
        // The screen's buttons moved the volume: the app still shows the value it read before.
        let screen = DemoDDCVolume(current: current)
        m.ddcByOutput[try XCTUnwrap(m.output).uid] = screen
        return (m, screen)
    }

    @MainActor
    func testAKeyStartsFromWhatTheScreenSaysNow() async throws {
        let (m, screen) = try model(screenAt: 80)
        m.applyMediaKey(.step(-1))
        await settle(m)
        XCTAssertEqual(m.panelVolume ?? 0, 0.8 - 1.0 / 16, accuracy: 0.0001)
        XCTAssertEqual(screen.current, DDC.rawVolume(0.8 - 1.0 / 16, maximum: 100))
    }

    @MainActor
    func testKeysPressedDuringTheReadAreAllCounted() async throws {
        let (m, _) = try model(screenAt: 20)
        m.applyMediaKey(.step(1))
        m.applyMediaKey(.step(1))
        await settle(m)
        XCTAssertEqual(m.panelVolume ?? 0, 0.2 + 2.0 / 16, accuracy: 0.0001)
    }

    @MainActor
    func testAReplyAfterAnOutputChangeMovesNothing() async throws {
        let (m, screen) = try model(screenAt: 20)
        m.applyMediaKey(.step(1))
        m.output = m.outputs.first
        m.panelVolume = 0.9
        await settle(m)
        XCTAssertEqual(m.panelVolume, 0.9)
        XCTAssertEqual(screen.current, 20)
    }
}
