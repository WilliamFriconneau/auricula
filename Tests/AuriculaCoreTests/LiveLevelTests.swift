// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class LiveLevelTests: XCTestCase {
    func testLiveLevel() {
        XCTAssertNil(LimiterDisplay.liveLevelDB(outputPeak: 0, volumeDB: 0, calibratedMaxDB: 100))
        XCTAssertEqual(LimiterDisplay.liveLevelDB(outputPeak: 1, volumeDB: -20, calibratedMaxDB: 100)!, 80,
                       accuracy: 0.001)
        XCTAssertEqual(LimiterDisplay.liveLevelDB(outputPeak: 0.1, volumeDB: 0, calibratedMaxDB: 100)!, 80,
                       accuracy: 0.001)
    }

    func testArrowsBetweenTiles() {
        func move(_ i: Int, _ dx: Int, _ dy: Int) -> Int {
            LimiterDisplay.gridIndex(from: i, count: 5, columns: 3, dx: dx, dy: dy)
        }
        XCTAssertEqual(move(0, -1, 0), 0)
        XCTAssertEqual(move(2, 1, 0), 3)
        XCTAssertEqual(move(4, 1, 0), 4)
        XCTAssertEqual(move(1, 0, 1), 4)
        XCTAssertEqual(move(2, 0, 1), 2)
        XCTAssertEqual(move(4, 0, -1), 1)
    }
}
