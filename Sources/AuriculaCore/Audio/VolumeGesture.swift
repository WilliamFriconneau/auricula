// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Scrolling over the menu bar icon, turned into a volume change.
public enum ScrollVolumePolicy {
    /// Points of trackpad travel for the whole volume range.
    public static let preciseRange = 200.0
    /// One notch of a mouse wheel.
    public static let notch = 1.0 / 32

    /// The change to apply, positive when the wheel or the fingers move up, whatever the
    /// "natural scrolling" preference. Momentum after the fingers left the trackpad is ignored.
    public static func delta(deltaY: Double, precise: Bool, inverted: Bool, momentum: Bool) -> Double {
        guard !momentum, deltaY != 0 else { return 0 }
        let up = inverted ? -deltaY : deltaY
        if precise { return up / preciseRange }
        return (up > 0 ? 1 : -1) * min(max(abs(up), 1), 4) * notch
    }
}

/// The macOS option "Play feedback when volume is changed".
public enum VolumeFeedbackPolicy {
    public static let preferenceKey = "com.apple.sound.beep.feedback"

    /// Holding Shift with a volume key inverts the option.
    public static func plays(optionOn: Bool, shift: Bool) -> Bool { optionOn != shift }
}
