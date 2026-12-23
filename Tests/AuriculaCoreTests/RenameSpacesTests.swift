// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class RenameSpacesTests: XCTestCase {
    func testSurroundingSpacesAreNotAFailure() async throws {
        let fake = FakeRaceDevice(projectId: 0x91)
        let dev = RaceDevice(transport: fake)
        try await dev.readAll()
        try await dev.rename(to: " Test Buds ")
        XCTAssertEqual(fake.name, "Test Buds")
        XCTAssertEqual(dev.state.name, "Test Buds")
    }
}
