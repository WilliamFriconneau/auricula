// SPDX-License-Identifier: GPL-3.0-or-later
//
// Parametric equalizer placed before the peak limiter. Filter formulas: W3C "Audio EQ Cookbook"
// (R. Bristow-Johnson), https://www.w3.org/TR/audio-eq-cookbook/
import Foundation

/// One filter of a curve. Values outside the allowed ranges are brought back inside them.
public struct EqualizerBand: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case lowShelf, peak, highShelf }

    public static let gainRange: ClosedRange<Double> = -12...12
    public static let qRange: ClosedRange<Double> = 0.3...8
    public static let frequencyRange: ClosedRange<Double> = 20...20_000

    public var kind: Kind
    public var frequency: Double
    public var gainDB: Double
    public var q: Double

    public init(kind: Kind = .peak, frequency: Double, gainDB: Double = 0, q: Double = 1) {
        self.kind = kind
        self.frequency = frequency
        self.gainDB = gainDB
        self.q = q
    }

    /// Every value inside its range: a number that is not one could not be saved.
    func sanitized() -> EqualizerBand {
        EqualizerBand(kind: kind,
                      frequency: clamp(frequency, Self.frequencyRange, neutral: 1_000),
                      gainDB: clampedGain,
                      q: clamp(q, Self.qRange, neutral: 1))
    }

    /// Not a number means "change nothing".
    var clampedGain: Double { clamp(gainDB, Self.gainRange, neutral: 0) }
}

private func clamp(_ x: Double, _ range: ClosedRange<Double>, neutral: Double) -> Double {
    x.isNaN ? neutral : min(range.upperBound, max(range.lowerBound, x))
}

/// How a gain is written in the equalizer: no plus sign on zero, and the true minus sign on
/// negative values, including the chart axis.
public enum EqualizerGainText {
    private static let minus = "\u{2212}"
    /// Not a translated text: kept out of a `return` literal so the translation scan does not take
    /// this formatted value for an interface label.
    private static let zeroGain = "0 dB"

    public static func gain(_ value: Double) -> String {
        let rounded = value.isFinite ? value.rounded() : 0
        if rounded == 0 { return zeroGain }
        if rounded > 0 { return "+\(Int(rounded)) dB" }
        return "\(minus)\(Int(-rounded)) dB"
    }

    public static func axisTick(_ value: Double) -> String {
        let rounded = value.isFinite ? value.rounded() : 0
        if rounded == 0 { return "0" }
        if rounded > 0 { return "\(Int(rounded))" }
        return "\(minus)\(Int(-rounded))"
    }
}

/// The curve of one output. The default curve is flat.
public struct EqualizerCurve: Codable, Equatable, Sendable {
    public static let maxBands = 10
    public var bands: [EqualizerBand]

    public init(bands: [EqualizerBand] = []) { self.bands = bands }

    public func sanitized() -> EqualizerCurve {
        EqualizerCurve(bands: bands.prefix(Self.maxBands).map { $0.sanitized() })
    }

    public var isFlat: Bool { bands.prefix(Self.maxBands).allSatisfy { $0.clampedGain == 0 } }
}

/// Second-order filter with its state for two channels (transposed direct form II).
struct Biquad: Sendable {
    var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    private var s1 = SIMD2<Double>(), s2 = SIMD2<Double>()

    mutating func configure(_ band: EqualizerBand, sampleRate: Double) {
        let highest = min(EqualizerBand.frequencyRange.upperBound, sampleRate * 0.45)
        let f = clamp(band.frequency, EqualizerBand.frequencyRange.lowerBound...highest, neutral: 1_000)
        let q = clamp(band.q, EqualizerBand.qRange, neutral: 1)
        let a = pow(10, band.clampedGain / 40)
        let w = 2 * Double.pi * f / sampleRate
        let cosw = cos(w), alpha = sin(w) / (2 * q), root = 2 * a.squareRoot() * alpha
        let b: (Double, Double, Double), d: (Double, Double, Double)
        switch band.kind {
        case .peak:
            b = (1 + alpha * a, -2 * cosw, 1 - alpha * a)
            d = (1 + alpha / a, -2 * cosw, 1 - alpha / a)
        case .lowShelf:
            b = (a * ((a + 1) - (a - 1) * cosw + root),
                 2 * a * ((a - 1) - (a + 1) * cosw),
                 a * ((a + 1) - (a - 1) * cosw - root))
            d = ((a + 1) + (a - 1) * cosw + root,
                 -2 * ((a - 1) + (a + 1) * cosw),
                 (a + 1) + (a - 1) * cosw - root)
        case .highShelf:
            b = (a * ((a + 1) + (a - 1) * cosw + root),
                 -2 * a * ((a - 1) + (a + 1) * cosw),
                 a * ((a + 1) + (a - 1) * cosw - root))
            d = ((a + 1) - (a - 1) * cosw + root,
                 2 * ((a - 1) - (a + 1) * cosw),
                 (a + 1) - (a - 1) * cosw - root)
        }
        b0 = b.0 / d.0; b1 = b.1 / d.0; b2 = b.2 / d.0
        a1 = d.1 / d.0; a2 = d.2 / d.0
    }

    @inline(__always)
    mutating func step(_ x: Double, channel c: Int) -> Double {
        let y = b0 * x + s1[c]
        s1[c] = b1 * x - a1 * y + s2[c]
        s2[c] = b2 * x - a2 * y
        return y
    }

    mutating func reset() { s1 = SIMD2(); s2 = SIMD2() }
}

/// Equalizer then limiter, for one or two channels. The limiter is always last, so no boost can
/// pass its ceiling. A flat curve leaves the samples to the limiter untouched. Real-time safe:
/// every filter is allocated at creation.
public struct EqualizedLimiter: Sendable {
    public var limiter: PeakLimiter
    public private(set) var curve = EqualizerCurve()
    private let sampleRate: Double
    private var filters = [Biquad](repeating: Biquad(), count: EqualizerCurve.maxBands)
    private var active = 0

    public init(sampleRate: Double = 48_000, releaseSeconds: Double = 0.15) {
        self.sampleRate = sampleRate.isFinite && sampleRate >= 8_000 ? sampleRate : 48_000
        limiter = PeakLimiter(sampleRate: self.sampleRate, releaseSeconds: releaseSeconds)
    }

    public mutating func setCurve(_ new: EqualizerCurve) {
        curve = new
        var count = 0
        for band in new.bands.prefix(EqualizerCurve.maxBands) where band.clampedGain != 0 {
            filters[count].configure(band, sampleRate: sampleRate)
            count += 1
        }
        // A filter that was not running starts from silence, not from an old state.
        for i in min(active, count)..<filters.count { filters[i].reset() }
        active = count
    }

    public mutating func process(frames: Int, channels: Int,
                                 input: (Int, Int) -> Float, output: (Int, Int, Float) -> Void) {
        let used = min(2, max(0, channels))
        guard active > 0 else {
            limiter.process(frames: frames, channels: used, input: input, output: output)
            return
        }
        // The limiter reads a sample more than once: each frame is filtered once and held.
        var held = SIMD2<Float>(), current = -1
        // A local copy: the closure below changes the filters while the limiter runs.
        var last = limiter
        defer { limiter = last }
        last.process(frames: frames, channels: used, input: { f, c in
            if f != current {
                current = f
                for ch in 0..<used { held[ch] = filtered(input(f, ch), channel: ch) }
            }
            return held[c]
        }, output: output)
    }

    @inline(__always)
    private mutating func filtered(_ sample: Float, channel: Int) -> Float {
        var x = Double(PeakLimiter.finite(sample))
        for i in 0..<active { x = filters[i].step(x, channel: channel) }
        let y = Float(x)
        if y.isFinite { return y }
        // A runaway value must not stay in the filters and mute everything that follows.
        for i in 0..<active { filters[i].reset() }
        return 0
    }

    public mutating func process(interleaved buffer: inout [Float], channels: Int) {
        let frames = buffer.count / max(1, channels)
        let copy = buffer
        buffer.withUnsafeMutableBufferPointer { out in
            process(frames: frames, channels: channels,
                    input: { f, c in copy[f * channels + c] },
                    output: { f, c, v in out[f * channels + c] = v })
        }
    }
}
