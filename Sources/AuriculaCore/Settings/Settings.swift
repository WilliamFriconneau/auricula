// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Stable key for a headphone. For Bluetooth devices Core Audio UIDs look like
/// "<address>:output" / "<address>:input"; both map to the same normalised address so
/// one override covers the headphone's output and microphone. Other devices use the UID.
/// Keys are stored only on this Mac.
public struct DeviceKey: Hashable, Codable, Sendable, CustomStringConvertible {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public init(coreAudioUID uid: String) {
        if let address = DeviceKey.bluetoothAddress(in: uid) {
            rawValue = "bt:" + address
        } else {
            rawValue = "uid:" + uid
        }
    }

    public var description: String { rawValue }

    /// Extracts a 6-byte address (separators '-' or ':') at the start of a UID, lower-cased with ':'.
    public static func bluetoothAddress(in uid: String) -> String? {
        let chars = Array(uid)
        guard chars.count >= 17 else { return nil }
        var parts: [String] = []
        for i in 0..<6 {
            let start = i * 3
            let pair = String(chars[start..<(start + 2)])
            guard pair.allSatisfy(\.isHexDigit) else { return nil }
            if i < 5 { guard chars[start + 2] == "-" || chars[start + 2] == ":" else { return nil } }
            parts.append(pair.lowercased())
        }
        if chars.count > 17 { guard chars[17] == ":" || chars[17] == "-" else { return nil } }
        return parts.joined(separator: ":")
    }
}

