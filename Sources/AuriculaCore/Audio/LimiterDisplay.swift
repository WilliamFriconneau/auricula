// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The risk category for a target maximum level (estimated dB SPL).
///
/// The bounds are Auricula's own choice, not an official rule:
/// - **safe**  : ≤ 80 dB.
/// - **loud**  : 81–90 dB.
/// - **risky** : > 90 dB.
///
/// WHO safe listening time per week: 80 dB, 40 h; 85 dB, 12 h 30; 90 dB, 4 h; 95 dB, 1 h 15;
/// 100 dB, 20 min (questions and answers of 6 March 2026):
/// https://www.who.int/news-room/questions-and-answers/item/deafness-and-hearing-loss-safe-listening
public enum RiskCategory: String, CaseIterable, Sendable {
    case safe, loud, risky

    /// Upper bound of the "safe" category (inclusive).
    public static let safeMaxDB: Double = 80
    /// Upper bound of the "loud" category (inclusive).
    public static let loudMaxDB: Double = 90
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

    /// Estimated level now, from the peak actually sent to the output. Nil on silence.
    public static func liveLevelDB(outputPeak: Float, volumeDB: Double, calibratedMaxDB: Double) -> Double? {
        guard outputPeak > 0.00001 else { return nil }
        return calibratedMaxDB + volumeDB + 20 * log10(Double(outputPeak))
    }

    /// The tile reached from `index` with an arrow key, in a grid of `columns`. Stays put at an edge.
    public static func gridIndex(from index: Int, count: Int, columns: Int, dx: Int, dy: Int) -> Int {
        if dx != 0 { return min(max(index + dx, 0), max(count - 1, 0)) }
        let next = index + dy * columns
        return next >= 0 && next < count ? next : index
    }

    /// The risk category for a target dB.
    public static func riskCategory(targetDB: Double) -> RiskCategory {
        if targetDB <= RiskCategory.safeMaxDB { return .safe }
        if targetDB <= RiskCategory.loudMaxDB { return .loud }
        return .risky
    }
}
