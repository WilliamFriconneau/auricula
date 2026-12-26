// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class StoredPaneTests: XCTestCase {
    func testKeepsPanesThatStillExist() {
        for name in ["casques", "limiteur", "general", "permissions"] {
            XCTAssertEqual(StoredPane.current(name), name)
        }
    }

    func testMapsPanesOfEarlierVersions() {
        XCTAssertEqual(StoredPane.current("micro"), "general")
        XCTAssertEqual(StoredPane.current("ecouteurs"), "casques")
        XCTAssertEqual(StoredPane.current(nil), "casques")
    }
}
