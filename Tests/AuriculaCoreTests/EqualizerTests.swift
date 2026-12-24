// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class EqualizerTests: XCTestCase {
    private func noise(_ count: Int, amplitude: Float) -> [Float] {
        var seed: UInt32 = 12_345
        return (0..<count).map { _ in
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return (Float(seed >> 8) / Float(1 << 23) - 1) * amplitude
        }
    }

    private func sine(_ frequency: Double, frames: Int, amplitude: Float) -> [Float] {
        (0..<frames * 2).map { Float(sin(2 * Double.pi * frequency * Double($0 / 2) / 48_000)) * amplitude }
    }

    private var boosted: EqualizerCurve {
        EqualizerCurve(bands: [EqualizerBand(kind: .lowShelf, frequency: 120, gainDB: 12),
                               EqualizerBand(frequency: 1_000, gainDB: 12, q: 8),
                               EqualizerBand(kind: .highShelf, frequency: 6_000, gainDB: 12)])
    }

    func testDefaultAndZeroGainCurvesAreFlat() {
        XCTAssertTrue(EqualizerCurve().isFlat)
        XCTAssertTrue(EqualizerCurve(bands: [EqualizerBand(frequency: 1_000)]).isFlat)
        XCTAssertTrue(EqualizerCurve(bands: [EqualizerBand(frequency: 1_000, gainDB: .nan)]).isFlat)
        XCTAssertFalse(boosted.isFlat)
    }

    func testFlatCurveLeavesTheSoundUnchanged() {
        var chain = EqualizedLimiter()
        chain.setCurve(EqualizerCurve(bands: [EqualizerBand(frequency: 1_000)]))
        var buffer = noise(4_096, amplitude: 0.9)
        let original = buffer
        chain.process(interleaved: &buffer, channels: 2)
        XCTAssertEqual(buffer, original)
    }

    func testFlatCurveGivesExactlyTheLimiterAlone() {
        var chain = EqualizedLimiter()
        var limiter = PeakLimiter()
        chain.limiter.setCeiling(dbfs: -15)
        limiter.setCeiling(dbfs: -15)
        var a = noise(9_600, amplitude: 1.2), b = a
        chain.process(interleaved: &a, channels: 2)
        limiter.process(interleaved: &b, channels: 2)
        XCTAssertEqual(a, b)
    }

    func testCeilingIsNeverExceededWhateverTheCurve() {
        let square: [Float] = (0..<9_600).map { ($0 / 96) % 2 == 0 ? 1 : -1 }
        for rate in [44_100.0, 48_000, 96_000] {
            for ceiling in [0.0, -6, -15, -40] {
                var chain = EqualizedLimiter(sampleRate: rate)
                chain.limiter.setCeiling(dbfs: ceiling)
                chain.setCurve(boosted)
                let limit = Float(LevelMath.linear(fromDB: ceiling))
                for signal in [noise(9_600, amplitude: 1.5), square, sine(1_000, frames: 4_800, amplitude: 1)] {
                    var buffer = signal
                    chain.process(interleaved: &buffer, channels: 2)
                    XCTAssertLessThanOrEqual(buffer.map(abs).max()!, limit, "\(rate) Hz, \(ceiling) dB")
                }
            }
        }
    }

    func testCeilingHoldsWhileTheCurveChanges() {
        var chain = EqualizedLimiter()
        chain.limiter.setCeiling(dbfs: -12)
        let limit = Float(LevelMath.linear(fromDB: -12))
        for curve in [boosted, EqualizerCurve(), boosted,
                      EqualizerCurve(bands: [EqualizerBand(frequency: 80, gainDB: -12)])] {
            chain.setCurve(curve)
            var buffer = noise(960, amplitude: 1)
            chain.process(interleaved: &buffer, channels: 2)
            XCTAssertLessThanOrEqual(buffer.map(abs).max()!, limit)
        }
    }

    func testBoostRaisesItsFrequencyAndSparesTheOthers() {
        func level(_ frequency: Double) -> Float {
            var chain = EqualizedLimiter()
            chain.setCurve(EqualizerCurve(bands: [EqualizerBand(frequency: 1_000, gainDB: 6, q: 2)]))
            var buffer = sine(frequency, frames: 9_600, amplitude: 0.2)
            chain.process(interleaved: &buffer, channels: 2)
            return buffer.suffix(4_800).map(abs).max()!
        }
        XCTAssertEqual(level(1_000), 0.2 * Float(LevelMath.linear(fromDB: 6)), accuracy: 0.005)
        XCTAssertEqual(level(60), 0.2, accuracy: 0.005)
        XCTAssertEqual(level(12_000), 0.2, accuracy: 0.005)
    }

    func testBrokenSamplesDoNotSilenceWhatFollows() {
        var chain = EqualizedLimiter()
        chain.setCurve(boosted)
        var broken: [Float] = [.nan, .infinity, -.infinity, .greatestFiniteMagnitude, .greatestFiniteMagnitude, 0]
        chain.process(interleaved: &broken, channels: 2)
        XCTAssertTrue(broken.allSatisfy { $0.isFinite && abs($0) <= 1 })
        var buffer = sine(1_000, frames: 4_800, amplitude: 0.1)
        chain.process(interleaved: &buffer, channels: 2)
        XCTAssertGreaterThan(buffer.suffix(960).map(abs).max()!, 0.05)
    }

    func testAbsurdSettingsStayUsable() {
        var chain = EqualizedLimiter(sampleRate: .nan)
        chain.setCurve(EqualizerCurve(bands: (0..<40).map { _ in
            EqualizerBand(frequency: .infinity, gainDB: 500, q: 0)
        }))
        chain.limiter.setCeiling(dbfs: -6)
        var buffer = noise(960, amplitude: 1)
        chain.process(interleaved: &buffer, channels: 2)
        XCTAssertTrue(buffer.allSatisfy { $0.isFinite && abs($0) <= Float(LevelMath.linear(fromDB: -6)) })
    }
}
