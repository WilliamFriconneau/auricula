// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// How the volume of the active output is controlled.
public enum DisplayVolumeRoute: Equatable, Sendable {
    /// The monitor answers DDC/CI: the slider moves the monitor's own volume.
    case ddc
    /// The system volume, for outputs that are not a screen.
    case coreAudio
    /// A screen without DDC/CI volume: no slider, a short message.
    case notAdjustable

    /// Whether the interface shows a slider the user can move.
    public var adjustable: Bool { self != .notAdjustable }
}

/// A screen (HDMI or DisplayPort) is adjusted by its own DDC/CI control or not at all: the
/// sound is never lowered on the Mac, and the macOS volume is not used as a fallback.
public enum DisplayVolumePolicy {
    public static func route(ddcResponds: Bool) -> DisplayVolumeRoute {
        ddcResponds ? .ddc : .notAdjustable
    }
}

/// Finds the screen behind an HDMI/DisplayPort audio output: its CoreAudio UID carries the
/// screen's "EDID UUID", sometimes followed by `_<number>`. Nothing is guessed: zero or
/// several matching screens give nil, and nothing is sent to any screen.
public enum DisplayMatcher {
    public static func index(audioUID: String, edidUUIDs: [String?]) -> Int? {
        var uid = audioUID.uppercased()
        if let cut = uid.lastIndex(of: "_") {
            let suffix = uid[uid.index(after: cut)...]
            if !suffix.isEmpty, suffix.allSatisfy(\.isNumber) { uid = String(uid[..<cut]) }
        }
        let matches = edidUUIDs.indices.filter {
            guard let edid = edidUUIDs[$0]?.uppercased(), !edid.isEmpty else { return false }
            return edid == uid || edid == audioUID.uppercased()
        }
        return matches.count == 1 ? matches[0] : nil
    }
}
