// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class HangRecoveryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    func testThreeRestartsThenStop() {
        var history: [Date] = []
        for _ in 0..<3 {
            let d = HangRecovery.decide(previous: history, now: now)
            XCTAssertTrue(d.restart)
            history = d.history
        }
        XCTAssertFalse(HangRecovery.decide(previous: history, now: now).restart)
    }

    func testOldRestartsAreForgotten() {
        let old = Array(repeating: now.addingTimeInterval(-601), count: 3)
        let d = HangRecovery.decide(previous: old, now: now)
        XCTAssertTrue(d.restart)
        XCTAssertEqual(d.history, [now])
    }

    func testTraceKeepsOnlyTheMainThreadAndNoPath() {
        let report = """
        Path:            /Users/someone/Applications/Auricula.app
        Call graph:
            830 Thread_1   DispatchQueue_1: com.apple.main-thread  (serial)
            + 830 start  (in dyld) + 1
            830 Thread_2
            + 830 other  (in libsystem) + 2

        Total number in stack:
        """
        let trace = HangRecovery.mainThreadTrace(sampleReport: report)
        XCTAssertTrue(trace.contains("main-thread"))
        XCTAssertTrue(trace.contains("start"))
        XCTAssertFalse(trace.contains("other"))
        XCTAssertFalse(trace.contains("/Users/"))
    }
}
