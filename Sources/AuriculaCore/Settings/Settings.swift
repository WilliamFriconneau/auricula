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

/// Fully specified settings (what the global level holds and what resolution returns).
public struct AudioSettings: Codable, Equatable, Sendable {
    /// Never let the headphone's own microphone become the default input.
    public var blockHeadsetMic: Bool = true
    /// Limit output level.
    public var limiterEnabled: Bool = false
    /// Target maximum, in estimated dB SPL.
    public var targetDB: Double = 85
    /// Estimated dB SPL of a full-scale signal at 100 % volume (user calibration).
    public var calibratedMaxDB: Double = 100
    /// Use the volume-cap fallback instead of the signal limiter.
    public var useVolumeCap: Bool = false

    public init() {}

    public init(blockHeadsetMic: Bool, limiterEnabled: Bool, targetDB: Double, calibratedMaxDB: Double, useVolumeCap: Bool) {
        self.blockHeadsetMic = blockHeadsetMic
        self.limiterEnabled = limiterEnabled
        self.targetDB = targetDB
        self.calibratedMaxDB = calibratedMaxDB
        self.useVolumeCap = useVolumeCap
    }

    public static let targetRange: ClosedRange<Double> = 60...110
    public static let calibrationRange: ClosedRange<Double> = 70...130
}

/// Per-device override: nil = inherit the global value.
public struct SettingsOverride: Codable, Equatable, Sendable {
    public var blockHeadsetMic: Bool?
    public var limiterEnabled: Bool?
    public var targetDB: Double?
    public var calibratedMaxDB: Double?
    public var useVolumeCap: Bool?

    public init(blockHeadsetMic: Bool? = nil, limiterEnabled: Bool? = nil, targetDB: Double? = nil,
                calibratedMaxDB: Double? = nil, useVolumeCap: Bool? = nil) {
        self.blockHeadsetMic = blockHeadsetMic
        self.limiterEnabled = limiterEnabled
        self.targetDB = targetDB
        self.calibratedMaxDB = calibratedMaxDB
        self.useVolumeCap = useVolumeCap
    }

    public var isEmpty: Bool { self == SettingsOverride() }

    public func applied(to base: AudioSettings) -> AudioSettings {
        var s = base
        if let v = blockHeadsetMic { s.blockHeadsetMic = v }
        if let v = limiterEnabled { s.limiterEnabled = v }
        if let v = targetDB { s.targetDB = v }
        if let v = calibratedMaxDB { s.calibratedMaxDB = v }
        if let v = useVolumeCap { s.useVolumeCap = v }
        return s
    }
}

public struct SettingsStore: Codable, Equatable, Sendable {
    public var global = AudioSettings()
    public var overrides: [DeviceKey: SettingsOverride] = [:]
    /// Display names for keys, so the override list is readable.
    public var names: [DeviceKey: String] = [:]

    public init() {}

    /// Global by default, per-device override on top.
    public func resolved(for key: DeviceKey?) -> AudioSettings {
        guard let key, let o = overrides[key] else { return global }
        return o.applied(to: global)
    }

    public func hasOverride(_ key: DeviceKey) -> Bool { !(overrides[key]?.isEmpty ?? true) }

    public mutating func update(_ key: DeviceKey, _ change: (inout SettingsOverride) -> Void) {
        var o = overrides[key] ?? SettingsOverride()
        change(&o)
        overrides[key] = o.isEmpty ? nil : o
    }

    public mutating func clearOverride(_ key: DeviceKey) {
        overrides[key] = nil
        names[key] = nil
    }

    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return try e.encode(self)
    }

    public static func decoded(from data: Data) -> SettingsStore {
        (try? JSONDecoder().decode(SettingsStore.self, from: data)) ?? SettingsStore()
    }
}
