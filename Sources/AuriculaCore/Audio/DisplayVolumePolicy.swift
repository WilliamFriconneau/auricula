// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// How the volume of a display connected over HDMI or DisplayPort is controlled.
public enum DisplayVolumeRoute: Equatable, Sendable {
    /// The monitor answers DDC/CI: the slider moves the monitor's own volume.
    case ddc
    /// macOS exposes a working volume for this display (some adapters and docks do).
    case coreAudio
    /// No hardware control answers: a software gain taps the system sound (macOS 14.2+).
    case software
    /// Nothing works: the interface shows that the display cannot be adjusted, not a dead slider.
    case notAdjustable

    /// Whether the interface shows a slider the user can move.
    public var adjustable: Bool { self != .notAdjustable }
}

/// Picks the route for a display, always in the same order of preference: the monitor's own
/// control first, then a volume macOS can set, then the software gain. A slider is only
/// shown for a route that works; a display with no working route is shown as not adjustable.
public enum DisplayVolumePolicy {
    public static func route(ddcResponds: Bool, coreAudioVolumeSettable: Bool,
                             softwareGainAvailable: Bool) -> DisplayVolumeRoute {
        if ddcResponds { return .ddc }
        if coreAudioVolumeSettable { return .coreAudio }
        if softwareGainAvailable { return .software }
        return .notAdjustable
    }
}
