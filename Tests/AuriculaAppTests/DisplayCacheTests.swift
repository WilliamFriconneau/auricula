// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
import AuriculaCore
@testable import AuriculaApp

final class DisplayCacheTests: XCTestCase {
    @MainActor
    func testACachedProbeDoesNotBringTheOldVolumeBack() throws {
        let m = AppModel.demoDisplay(ddcResponds: true)
        let screen = try XCTUnwrap(m.output)
        m.displayCache[screen.uid] = AppModel.DisplayProbe(reply: .value(current: 80, maximum: 100),
                                                           mute: .value(current: DDC.Mute.off, maximum: 2),
                                                           controller: m.ddcByOutput[screen.uid])
        m.resolveDisplayRoute(for: screen)
        XCTAssertEqual(m.panelVolume, 0.8)
        m.setPanelVolume(0.2)
        m.setPanelMuted(true)
        m.resolveDisplayRoute(for: screen)
        XCTAssertEqual(m.panelVolume, 0.2)
        XCTAssertTrue(m.panelMuted)
    }
}
