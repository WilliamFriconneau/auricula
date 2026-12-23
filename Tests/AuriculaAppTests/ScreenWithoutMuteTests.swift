// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
import AuriculaCore
@testable import AuriculaApp

final class ScreenWithoutMuteTests: XCTestCase {
    @MainActor
    func testMuteNeverShowsOnAScreenThatCannotMute() throws {
        let m = AppModel.demoDisplay(ddcResponds: true)
        let screen = try XCTUnwrap(m.output)
        m.displayCache[screen.uid] = AppModel.DisplayProbe(reply: .value(current: 40, maximum: 100),
                                                           mute: .unsupported,
                                                           controller: m.ddcByOutput[screen.uid])
        m.resolveDisplayRoute(for: screen)
        XCTAssertFalse(m.ddcMuteSupported)
        m.toggleMute()
        XCTAssertFalse(m.panelMuted)
    }
}
