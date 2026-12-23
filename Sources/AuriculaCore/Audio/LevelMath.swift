// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// dB arithmetic for the limiter. All SPL figures are ESTIMATES: macOS cannot measure the
/// sound pressure at the ear. The model is
///
///     estimated SPL = calibratedMaxDB + volumeDB + signalDBFS
///
/// where calibratedMaxDB is the user's calibration (level of a full-scale signal at 100 %
/// volume), volumeDB is the device volume relative to its maximum (<= 0) and signalDBFS the
/// digital signal level (<= 0 for unclipped audio).
public enum LevelMath {
    public static let floorDB: Double = -120

    public static func linear(fromDB db: Double) -> Double { pow(10, db / 20) }

    public static func db(fromLinear x: Double) -> Double {
        x <= 0 ? floorDB : max(floorDB, 20 * log10(x))
    }

    /// Fallback when the device exposes no dB scale: assume an audio taper where the
    /// scalar is roughly the square root of power (volumeDB = 40 log10(scalar)). Estimate.
    public static func estimatedVolumeDB(fromScalar s: Double) -> Double {
        s <= 0 ? floorDB : max(floorDB, 40 * log10(min(1, s)))
    }

    public static func estimatedScalar(fromVolumeDB db: Double) -> Double {
        db <= floorDB ? 0 : min(1, pow(10, db / 40))
    }

    public static func estimatedSPL(calibratedMaxDB: Double, volumeDB: Double, signalDBFS: Double) -> Double {
        calibratedMaxDB + min(0, volumeDB) + signalDBFS
    }

    /// Ceiling in dBFS so that the output never exceeds targetDB at the current volume.
    /// Clamped to [-60, 0]: at 0 the limiter is transparent for unclipped audio.
    public static func limiterCeilingDBFS(targetDB: Double, calibratedMaxDB: Double, volumeDB: Double) -> Double {
        min(0, max(-60, targetDB - calibratedMaxDB - min(0, volumeDB)))
    }

    /// The loudest channel; nil (unknown) if any channel cannot be read.
    public static func loudestVolumeDB(_ channels: [Double?]) -> Double? {
        let known = channels.compactMap { $0 }
        return known.count == channels.count ? known.max() : nil
    }

    /// Volume-cap fallback: highest volume (dB below max) such that full-scale audio
    /// stays at or below targetDB.
    public static func volumeCapDB(targetDB: Double, calibratedMaxDB: Double) -> Double {
        min(0, targetDB - calibratedMaxDB)
    }
}
