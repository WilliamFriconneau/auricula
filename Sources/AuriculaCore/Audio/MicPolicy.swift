// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Minimal description of a Core Audio input device, for the microphone policy.
public struct InputDeviceInfo: Equatable, Sendable {
    public enum Transport: Equatable, Sendable { case builtIn, bluetooth, usb, virtual, other }
    public var id: UInt32
    public var uid: String
    public var name: String
    public var transport: Transport
    public var isAlive: Bool

    public init(id: UInt32, uid: String, name: String, transport: Transport, isAlive: Bool = true) {
        self.id = id
        self.uid = uid
        self.name = name
        self.transport = transport
        self.isAlive = isAlive
    }
}

/// Decides whether the default input must be moved off a Bluetooth headset microphone,
/// and to which device. Original logic (no third-party code).
public enum MicPolicy {
    /// Whether a headset microphone (a live Bluetooth input) is present, i.e. whether blocking it can matter.
    public static func headsetMicPresent(_ inputs: [InputDeviceInfo]) -> Bool {
        inputs.contains { $0.isAlive && $0.transport == .bluetooth }
    }

    /// True when the user picked this input themselves in the Auricula interface: the blocker
    /// must then leave it alone and say so, never switch away from it in silence.
    public static func isExplicitChoice(_ current: InputDeviceInfo, settings: SettingsStore) -> Bool {
        settings.global.explicitInputUID == current.uid
    }

    /// What the blocker must do with the default input.
    public enum Decision: Equatable, Sendable {
        /// Nothing to do.
        case leave
        /// Move the input away from the headset microphone.
        case move(to: InputDeviceInfo)
        /// The user's own choice contradicts the blocker: nothing moves, the app says it.
        case conflict
    }

    /// The full decision: an input the user chose explicitly always wins over the blocker,
    /// and the contradiction is reported instead of being undone in silence.
    public static func decide(current: InputDeviceInfo?, inputs: [InputDeviceInfo],
                              settings: SettingsStore) -> Decision {
        guard let current else { return .leave }
        guard current.transport == .bluetooth, settings.global.blockHeadsetMic else { return .leave }
        if isExplicitChoice(current, settings: settings) { return .conflict }
        if let target = replacement(current: current, inputs: inputs,
                                    settings: settings,
                                    preferredUID: settings.global.explicitInputUID) {
            return .move(to: target)
        }
        return .leave
    }

    /// The second look, shortly after a move: nil when the person has chosen this input since.
    public static func moveAgain(from previous: UInt32, current: InputDeviceInfo?, inputs: [InputDeviceInfo],
                                 settings: SettingsStore) -> InputDeviceInfo? {
        guard let current, current.id == previous,
              case .move(let target) = decide(current: current, inputs: inputs, settings: settings) else { return nil }
        return target
    }

    /// Returns the device to switch to, or nil to leave the default input alone.
    public static func replacement(current: InputDeviceInfo?, inputs: [InputDeviceInfo],
                                   settings: SettingsStore, preferredUID: String? = nil) -> InputDeviceInfo? {
        guard let current, current.transport == .bluetooth else { return nil }
        guard settings.global.blockHeadsetMic else { return nil }
        let candidates = inputs.filter { $0.isAlive && $0.transport != .bluetooth && $0.id != current.id }
        if let preferredUID, let p = candidates.first(where: { $0.uid == preferredUID }) { return p }
        // Built-in first, then wired (USB / other), virtual devices last.
        let order: [InputDeviceInfo.Transport] = [.builtIn, .usb, .other, .virtual]
        for t in order { if let d = candidates.first(where: { $0.transport == t }) { return d } }
        return nil
    }
}
