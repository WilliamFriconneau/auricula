// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class NothingConfirmTests: XCTestCase {
    func testAnIgnoredWriteIsNotReportedAsDone() async throws {
        let fake = FakeNothingDevice()
        let dev = NothingDevice(transport: fake, model: NothingCatalog.model(base: "B170"))
        dev.readSpacing = 0
        try await dev.readAll()
        fake.ignoresWrites = true
        do { try await dev.setEQ(3); XCTFail("not confirmed") } catch {}
        XCTAssertEqual(dev.state.eqIndex, 0)
    }
}
