// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The risk category for a target maximum level (estimated dB SPL).
///
/// Thresholds (documented):
/// - **safe**  : ≤ 85 dB. Based on WHO guidelines for 4-hour exposure.
/// - **loud**  : 86–95 dB. Can cause hearing damage with prolonged exposure.
/// - **risky** : > 95 dB. Can cause hearing damage even for short durations.
public enum RiskCategory: String, CaseIterable, Sendable {
    case safe, loud, risky

    /// Upper bound of the "safe" category (inclusive).
    public static let safeMaxDB: Double = 85
    /// Upper bound of the "loud" category (inclusive).
    public static let loudMaxDB: Double = 95
}

/// Mapping between the target level (dB) and the volume-slider percentage,
/// and the risk category. All figures are estimates: macOS cannot measure the
/// sound pressure at the ear.
public enum LimiterDisplay {
    /// The percentage of the volume slider that corresponds to the target dB.
    /// Assumes a full-scale signal (the loudest possible audio, signalDBFS = 0).
    ///
    /// - Returns: a value in 0...100.
    public static func volumePercent(targetDB: Double, calibratedMaxDB: Double) -> Double {
        let volumeDB = LevelMath.volumeCapDB(targetDB: targetDB, calibratedMaxDB: calibratedMaxDB)
        let scalar = LevelMath.estimatedScalar(fromVolumeDB: volumeDB)
        return scalar * 100
    }

    /// The risk category for a target dB.
    public static func riskCategory(targetDB: Double) -> RiskCategory {
        if targetDB <= RiskCategory.safeMaxDB { return .safe }
        if targetDB <= RiskCategory.loudMaxDB { return .loud }
        return .risky
    }
}
