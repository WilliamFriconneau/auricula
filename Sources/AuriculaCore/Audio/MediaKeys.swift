// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The hardware keys we act on, by the code macOS reports in NX_SYSDEFINED events
/// (IOKit/hidsystem/ev_keymap.h: NX_KEYTYPE_SOUND_UP, _DOWN, _MUTE).
public enum MediaKey: UInt32, Equatable, Sendable {
    case soundUp = 0
    case soundDown = 1
    case mute = 2
}

/// A press or release of one of those keys.
public enum MediaKeyEvent: Equatable, Sendable {
    case keyDown(MediaKey)
    case keyUp(MediaKey)
}

/// What a key press does to a display's volume.
public enum MediaKeyAction: Equatable, Sendable {
    case step(Int)
    case toggleMute
}

/// Pure logic behind the keyboard control of display volume. The event tap lives in the app
/// layer; what happens to each event is decided here, and tested.
public enum MediaKeyPolicy {
    /// Key and press state from the `data1` field of an NX_SYSDEFINED event: the key code sits
    /// in bits 16-31, and bits 8-15 hold 0x0A for a press and 0x0B for a release.
    public static func event(data1: Int) -> MediaKeyEvent? {
        let code = UInt32((data1 >> 16) & 0xFFFF)
        guard let key = MediaKey(rawValue: code) else { return nil }
        let state = (data1 >> 8) & 0xFF
        if state == 0x0A { return .keyDown(key) }
        if state == 0x0B { return .keyUp(key) }
        return nil
    }

    /// True when Auricula must swallow the event and apply the change itself. Only when the
    /// user turned the option on and the active output is a display whose DDC/CI control was
    /// verified; otherwise the keys keep their normal system behaviour.
    public static func intercepts(_ event: MediaKeyEvent, route: DisplayVolumeRoute,
                                  keyboardControlEnabled: Bool) -> Bool {
        guard keyboardControlEnabled, route == .ddc else { return false }
        if case .keyDown = event { return true }
        return false
    }

    /// What an intercepted key press does.
    public static func action(for event: MediaKeyEvent) -> MediaKeyAction? {
        guard case .keyDown(let key) = event else { return nil }
        switch key {
        case .soundUp: return .step(8)
        case .soundDown: return .step(-8)
        case .mute: return .toggleMute
        }
    }
}

/// What the keyboard option becomes once the Accessibility permission is read again. The keys
/// are on by default for adjustable screens, as soon as the permission is given.
public enum KeyboardPermissionPolicy {
    /// `refused`: the permission was missing when the option was wanted.
    /// `optedOut`: the user switched the option off themselves.
    public static func resolve(trusted: Bool, refused: Bool, optionOn: Bool,
                               optedOut: Bool) -> (optionOn: Bool, refused: Bool) {
        if trusted { return (!optedOut, false) }
        // Withdrawn while on: keep the choice, say what is missing.
        return (optionOn, refused || optionOn)
    }
}
