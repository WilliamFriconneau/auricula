// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Stereo-linked brick-wall peak limiter for real-time use (no allocation, no locks).
/// Attack is instantaneous (the gain is computed from the sample it is applied to, so the
/// output never exceeds the ceiling); release is exponential.
public struct PeakLimiter: Sendable {
    public private(set) var ceiling: Float = 1
    private var gain: Float = 1
    private var releaseCoeff: Float = 0
    /// Peak of the last processed block, before and after limiting (linear).
    public private(set) var lastInputPeak: Float = 0
    public private(set) var lastOutputPeak: Float = 0
    /// Lowest gain reached in the last block (1 = no reduction).
    public private(set) var lastMinGain: Float = 1

    public init(sampleRate: Double = 48_000, releaseSeconds: Double = 0.15) {
        setRelease(seconds: releaseSeconds, sampleRate: sampleRate)
    }

    public mutating func setRelease(seconds: Double, sampleRate: Double) {
        releaseCoeff = Float(exp(-1 / max(1, seconds * sampleRate)))
    }

    public mutating func setCeiling(dbfs: Double) {
        // Not a number would compare as 0 dB (no limit): take the strictest ceiling instead.
        ceiling = Float(LevelMath.linear(fromDB: dbfs.isNaN ? -60 : min(0, dbfs)))
    }

    /// Processes `frames` frames. `input(frame, channel)` reads a sample, `output(frame, channel, value)`
    /// writes one. Channels are linked: one gain for all channels of a frame.
    @inline(__always)
    public mutating func process(frames: Int, channels: Int,
                                 input: (Int, Int) -> Float, output: (Int, Int, Float) -> Void) {
        var inPeak: Float = 0, outPeak: Float = 0, minGain: Float = 1
        for f in 0..<frames {
            var peak: Float = 0
            for c in 0..<channels { peak = max(peak, abs(PeakLimiter.finite(input(f, c)))) }
            // Release toward unity.
            gain = 1 - (1 - gain) * releaseCoeff
            if peak * gain > ceiling { gain = ceiling / peak }
            for c in 0..<channels {
                var v = PeakLimiter.finite(input(f, c)) * gain
                // Safety clip against rounding.
                if v > ceiling { v = ceiling } else if v < -ceiling { v = -ceiling }
                output(f, c, v)
                outPeak = max(outPeak, abs(v))
            }
            inPeak = max(inPeak, peak)
            minGain = min(minGain, gain)
        }
        lastInputPeak = inPeak
        lastOutputPeak = outPeak
        lastMinGain = minGain
    }

    /// A broken sample (NaN, infinity) is played as silence.
    @inline(__always)
    static func finite(_ x: Float) -> Float { x.isFinite ? x : 0 }

    /// Convenience for interleaved buffers.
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
