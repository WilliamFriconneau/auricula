// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The levels offered in the menu bar menu's "Maximum Level" submenu. A menu holds a few round
/// values, grouped by risk; the exact level is set with the slider in Settings.
public enum LevelMenu {
    /// Round values, five of them: a submenu stays short.
    public static let presets = [75, 80, 85, 90, 95]

    public struct Group: Equatable, Sendable {
        public let category: RiskCategory
        public let levels: [Int]
    }

    /// The presets and the level in use (when it is not one of them), by risk, lowest first.
    /// Without a level in use (nothing to limit), the presets only.
    public static func groups(current targetDB: Double?) -> [Group] {
        let levels = Set(presets + (targetDB.map { [selected($0)] } ?? [])).sorted()
        return RiskCategory.allCases.compactMap { category in
            let own = levels.filter { LimiterDisplay.riskCategory(targetDB: Double($0)) == category }
            return own.isEmpty ? nil : Group(category: category, levels: own)
        }
    }

    /// The level shown as selected for a target.
    public static func selected(_ targetDB: Double) -> Int { Int(targetDB.rounded()) }
}
