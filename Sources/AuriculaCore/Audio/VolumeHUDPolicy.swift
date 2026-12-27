// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The volume HUD Auricula draws for changes it makes itself: the volume keys it takes for a
/// DDC/CI screen, and scrolling over its menu bar icon. macOS draws its own HUD for the keys it
/// keeps; this one must stay out of the way there.
public enum VolumeHUDPolicy {
    /// How long the HUD stays fully visible after the last change, like the macOS HUD.
    public static let hold: TimeInterval = 1.5
    /// Fade out at the end.
    public static let fade: TimeInterval = 0.22
    /// The bar is split into 16 steps, as the system volume HUD is.
    public static let segments = 16

    /// The filled part of the bar, 0...1. Muted is an empty bar, never the old level.
    public static func fraction(volume: Double?, muted: Bool) -> Double {
        guard !muted, let volume, volume.isFinite else { return 0 }
        return min(1, max(0, volume))
    }

    /// How many of the 16 segments are lit.
    public static func filledSegments(volume: Double?, muted: Bool) -> Int {
        let value = fraction(volume: volume, muted: muted)
        return Int((value * Double(segments)).rounded())
    }
}
