// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The transport type of an audio output device, as exposed by CoreAudio.
/// Kept in the core so the policy is testable without CoreAudio.
public enum OutputTransport: Equatable, Sendable, Codable {
    case unknown
    case builtIn
    case usb
    case fireWire
    case network
    case display
    case bluetooth
    case virtual
    case aggregate
    case autoAggregate
    case bluetoothLE

    /// Maps the raw CoreAudio `kAudioDeviceTransportType…` value.
    public init(rawValue: UInt32) {
        switch rawValue {
        case 1: self = .builtIn
        case 2: self = .usb
        case 3: self = .fireWire
        case 4: self = .network
        case 5: self = .display
        case 6: self = .bluetooth
        case 7: self = .virtual
        case 8: self = .aggregate
        case 9: self = .autoAggregate
        case 10: self = .bluetoothLE
        default: self = .unknown
        }
    }
}

/// Decides whether the limiter should act on a given output device.
///
/// Rule: act only when the output is a headphone or earbuds (Bluetooth, USB, or a jack on a
/// built-in port). Do not act on built-in speakers, HDMI/Display, or software devices.
///
/// Limit: on a built-in port the transport stays `builtIn` whether the jack is empty or a
/// headphone is plugged in, so the decision falls back to the device name. macOS usually
/// renames the device when a headphone is plugged in (e.g. "… Headphones"), but this is not
/// guaranteed; when the name is ambiguous the policy does not act (safer).
public enum OutputDevicePolicy {
    /// Returns true when the limiter should act on this output device.
    public static func shouldAct(name: String, transport: OutputTransport) -> Bool {
        switch transport {
        case .bluetooth, .bluetoothLE, .usb:
            // Bluetooth and USB audio devices are headphones or earbuds.
            return true
        case .display, .virtual, .aggregate, .autoAggregate, .fireWire, .network, .unknown:
            // Speakers, HDMI, software devices, or unknown: do not act.
            return false
        case .builtIn:
            return builtInIsHeadphone(name: name)
        }
    }

    /// On a built-in port, distinguish speakers from a plugged-in headphone via the name.
    private static func builtInIsHeadphone(name: String) -> Bool {
        let lower = name.lowercased()
        // Built-in speakers: the name mentions speakers.
        if lower.contains("speaker") || lower.contains("haut-parleur") || lower.contains("haut parleur") {
            return false
        }
        // A plugged-in headphone: the name mentions a headphone, headset, or jack.
        if lower.contains("headphone") || lower.contains("headset")
            || lower.contains("earbud") || lower.contains("casque")
            || lower.contains("jack") || lower.contains("écouteur") {
            return true
        }
        // Ambiguous: do not act (safer).
        return false
    }
}
