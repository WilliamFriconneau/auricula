// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class LimiterBrokenInputTests: XCTestCase {
    func testNoInputEverExceedsTheCeiling() {
        let odd: [Float] = [0, -0, .nan, .infinity, -.infinity, .greatestFiniteMagnitude, -.greatestFiniteMagnitude,
                            .leastNonzeroMagnitude, 1, -1, 40, 0.5]
        for rate in [8_000.0, 16_000, 44_100, 48_000, 192_000, 0, -1, .nan, .infinity] {
            var l = PeakLimiter(sampleRate: rate)
            l.setCeiling(dbfs: -15)
            let ceiling = Float(LevelMath.linear(fromDB: -15))
            var buffer = (0..<480).map { odd[$0 % odd.count] }
            l.process(interleaved: &buffer, channels: 2)
            XCTAssertTrue(buffer.allSatisfy { $0.isFinite && abs($0) <= ceiling }, "rate \(rate)")
            var after: [Float] = [0.9, 0.9]
            l.process(interleaved: &after, channels: 2)
            XCTAssertTrue(after.allSatisfy { $0.isFinite && abs($0) <= ceiling }, "rate \(rate)")
        }
    }

    func testACeilingThatIsNotANumberIsStrict() {
        var l = PeakLimiter()
        l.setCeiling(dbfs: .nan)
        XCTAssertLessThan(l.ceiling, 0.002)
    }
}
