// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaApp

final class PanelWindowFitTests: XCTestCase {
    func testAShorterPanelKeepsItsTopEdge() {
        let window = NSRect(x: 100, y: 200, width: 308, height: 500)
        let fitted = PanelWindowFit.fitted(window, height: 235)
        XCTAssertEqual(fitted.maxY, window.maxY)
        XCTAssertEqual(fitted.height, 235)
        XCTAssertEqual(fitted.minX, 100)
    }
}
