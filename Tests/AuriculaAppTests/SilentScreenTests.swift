// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
import AuriculaCore
@testable import AuriculaApp

private final class SilentScreen: DDCVolumeControlling {
    func readVolume() -> DDC.Reply? { nil }
    func writeVolume(_ raw: UInt16) -> Bool { false }
    func readMute() -> DDC.Reply? { nil }
    func writeMute(_ on: Bool) -> Bool { false }
}

final class SilentScreenTests: XCTestCase {
    /// Lets the DDC queue finish, then the reply it posted to the main queue.
    @MainActor
    private func settle(_ m: AppModel) async {
        m.ddcWorkQueue.sync {}
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
    }

    @MainActor
    private func silentModel() throws -> AppModel {
        let m = AppModel.demoDisplay(ddcResponds: true)
        m.ddcByOutput[try XCTUnwrap(m.output).uid] = SilentScreen()
        return m
    }

    @MainActor
    func testFailedReadRemovesTheSlider() async throws {
        let m = try silentModel()
        m.panelOpened()
        await settle(m)
        XCTAssertEqual(m.route, .notAdjustable)
        XCTAssertNil(m.panelVolume)
        XCTAssertNotNil(m.volumeNote)
    }

    @MainActor
    func testFailedWriteRemovesTheSlider() async throws {
        let m = try silentModel()
        m.setPanelVolume(0.5)
        await settle(m)
        XCTAssertEqual(m.route, .notAdjustable)
        XCTAssertNil(m.panelVolume)
    }

    @MainActor
    func testALateReplyDoesNotMoveAnotherOutput() async {
        let m = AppModel.demoDisplay(ddcResponds: true)
        m.panelOpened()
        m.output = m.outputs.first
        m.panelVolume = 0.9
        await settle(m)
        XCTAssertEqual(m.panelVolume, 0.9)
    }
}
