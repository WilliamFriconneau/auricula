// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class StoredPaneTests: XCTestCase {
    func testKeepsPanesThatStillExist() {
        for name in ["outputs", "limiter", "general", "permissions"] {
            XCTAssertEqual(StoredPane.current(name), name)
        }
    }

    func testMapsPanesOfEarlierVersions() {
        XCTAssertEqual(StoredPane.current("micro"), "general")
        // Names saved by earlier versions, kept as they were written on disk.
        XCTAssertEqual(StoredPane.current("limiteur"), "limiter")
        XCTAssertEqual(StoredPane.current("casques"), "outputs")
        XCTAssertEqual(StoredPane.current("ecouteurs"), "outputs")
        XCTAssertEqual(StoredPane.current(nil), "outputs")
    }
}
