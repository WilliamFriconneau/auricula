// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
import AuriculaCore
@testable import AuriculaApp

/// Never reached: a rename on a device that was not read is refused before anything is sent.
private final class SilentTransport: ByteTransport {
    var onBytes: (([UInt8]) -> Void)?
    func send(_ bytes: [UInt8]) throws {}
}

final class RenameErrorTests: XCTestCase {
    @MainActor
    func testFailedRenameIsReportedApartFromTheStatusLine() async {
        let controller = HeadphoneController()
        controller.use(RaceDevice(transport: SilentTransport()))
        let before = controller.status
        await controller.renameRace("New name")?.value
        XCTAssertNotNil(controller.renameError)
        // The battery line takes the status line's place: the error must not depend on it.
        XCTAssertEqual(controller.status, before)
        controller.disconnect()
        XCTAssertNil(controller.renameError)
    }
}
