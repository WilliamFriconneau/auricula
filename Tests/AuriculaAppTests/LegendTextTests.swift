// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaApp

@MainActor
final class LegendTextTests: XCTestCase {
    func testNoLineStartsOrEndsOnADot() {
        let layouts = LegendText.layouts(["Bluetooth", "Right 80%", "Volume limited to about 80 dB"])
        for text in [layouts.oneLine, layouts.lastApart, layouts.onePerLine] {
            for line in text.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                XCTAssertFalse(trimmed.hasPrefix("·"), text)
                XCTAssertFalse(trimmed.hasSuffix("·"), text)
            }
        }
    }

    func testTheLastPartTakesItsOwnLine() {
        let layouts = LegendText.layouts(["Screen", "Volume not limited"])
        XCTAssertEqual(layouts.lastApart, "Screen\nVolume not limited")
        XCTAssertEqual(LegendText.layouts(["Built-in"]).lastApart, "Built-in")
    }
}
