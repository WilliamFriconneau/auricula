// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class EmptyReadTests: XCTestCase {
    func testAnEmptyOrCutAnswerIsNotARead() {
        for command in [NothingCommand.readANC, NothingCommand.readEQ, NothingCommand.readListeningMode,
                        NothingCommand.readLowLatency, NothingCommand.readInEar] {
            XCTAssertFalse(NothingDecode.isReadable(command, []))
        }
        XCTAssertFalse(NothingDecode.isReadable(NothingCommand.readANC, [1]))
        XCTAssertFalse(NothingDecode.isReadable(NothingCommand.readInEar, [1, 1]))
        XCTAssertTrue(NothingDecode.isReadable(NothingCommand.readANC, [1, 5, 0]))
    }
}
