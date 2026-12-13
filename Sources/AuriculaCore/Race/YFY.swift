// SPDX-License-Identifier: GPL-3.0-or-later
//
// YFY / TigerBuilder settings protocol over RACE vendor command 0x2100.
// Byte positions and value tables come from the protocol notes of the MIT-licensed
// airreps-studio project (see NOTICE.md). Independent implementation.
import Foundation

public struct EarbudLevel: Equatable, Sendable {
    public var percent: Int
    public var charging: Bool
    init?(byte: UInt8) {
        let pct = Int(byte & 0x7F)
        guard pct <= 100 else { return nil }
        percent = pct
        charging = byte & 0x80 != 0
    }
}

public struct RaceBattery: Equatable, Sendable {
    public var right: EarbudLevel?
    public var left: EarbudLevel?
    public var caseLevel: EarbudLevel?
    public var bothConnected: Bool
    public var leftIsPrimary: Bool

    /// Parses [right, left, case, status].
    init?(bytes: ArraySlice<UInt8>) {
        guard bytes.count >= 4 else { return nil }
        let b = Array(bytes.prefix(4))
        right = EarbudLevel(byte: b[0])
        left = EarbudLevel(byte: b[1])
        caseLevel = EarbudLevel(byte: b[2])
        bothConnected = b[3] & 0x7F == 5
        leftIsPrimary = b[3] & 0x80 != 0
    }
}

/// Parsed answer to vendor sub-command 0x09 ("CHECK_DEVICE").
public struct CheckDeviceInfo: Equatable, Sendable {
    public struct Flags1: OptionSet, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }
        public static let heySiri = Flags1(rawValue: 0x01)
        public static let battery = Flags1(rawValue: 0x04)
        public static let gameMode = Flags1(rawValue: 0x08)
        public static let fiveTaps = Flags1(rawValue: 0x10)
        public static let wind = Flags1(rawValue: 0x20)
        /// Set = ear detection is NOT available.
        public static let hidesEarDetection = Flags1(rawValue: 0x40)
        /// Set = settings are written with sub-command 0x0F; clear = legacy 0x0B.
        public static let newProtocol = Flags1(rawValue: 0x80)
    }

    public var raw: [UInt8]
    public var projectId: UInt8
    public var flags1: Flags1
    public var chipCode: UInt8
    public var caseVersion: UInt8
    public var flags2: UInt8
    public var battery: RaceBattery?

    public init?(payload p: [UInt8]) {
        guard p.count >= 8, p[0] == YFYSubcommand.checkDevice.rawValue else { return nil }
        raw = p
        projectId = p[1]
        flags1 = Flags1(rawValue: p[2])
        chipCode = p[5]
        caseVersion = p[6]
        flags2 = p[7]
        battery = flags1.contains(.battery) && p.count >= 13 ? RaceBattery(bytes: p[9..<13]) : nil
    }
}

/// Raw settings array from sub-command 0x0A. Setting N lives at payload[N]; 0xFF = unsupported.
public struct YFYSettingsSnapshot: Equatable, Sendable {
    public var raw: [UInt8]

    /// Valid only if payload[0] == 0x0A and payload[3] is 0 or 1.
    public init?(payload p: [UInt8]) {
        guard p.count > 3, p[0] == YFYSubcommand.readSettings.rawValue, p[3] <= 1 else { return nil }
        raw = p
    }

    public subscript(id: UInt8) -> UInt8? {
        let i = Int(id)
        guard i > 0, i < raw.count, raw[i] != 0xFF else { return nil }
        return raw[i]
    }

    public func isSupported(_ setting: YFYSetting) -> Bool { self[setting.rawValue] != nil }
}

/// The settings Auricula exposes. Raw value = setting id (index in the 0x0A array).
///
/// Labels and value tables are the ones the MIT-licensed airreps-studio client uses for the
/// YFY (TigerBuilder) projects, so the app shows the same names as the Studio (see NOTICE.md).
public enum YFYSetting: UInt8, CaseIterable, Sendable {
    case earDetection = 1
    case popup = 3
    case doubleTapLeft = 4
    case doubleTapRight = 5
    case longPressLeft = 6
    case longPressRight = 7
    case ancScene = 8
    case ancMode = 9
    case eqPreset = 10
    case gameMode = 11
    case tripleTapLeft = 12
    case tripleTapRight = 13
    case fiveTapLeft = 14
    case fiveTapRight = 15
    case windNoise = 16
    case headTracking = 20
    case multipoint = 36

    /// Accepted values for writes.
    public var allowedValues: ClosedRange<UInt16> {
        switch self {
        case .earDetection, .gameMode, .windNoise, .popup: return 0...1
        case .doubleTapLeft, .doubleTapRight: return 0...4
        case .longPressLeft, .longPressRight: return 0...11
        case .ancScene: return 1...3
        case .ancMode: return 1...4
        case .eqPreset: return 0...15
        case .tripleTapLeft, .tripleTapRight: return 0...2
        case .fiveTapLeft, .fiveTapRight: return 0...1
        case .headTracking: return 1...3
        case .multipoint: return 1...2
        }
    }

    /// Option labels for the UI, value -> label. Empty = numeric.
    public var options: [(UInt16, String)] {
        switch self {
        case .ancMode: return [(1, "Off"), (2, "Noise cancelling"), (3, "Transparency"), (4, "Adaptive")]
        case .ancScene: return [(1, "Traffic"), (2, "Indoor"), (3, "Meditation")]
        case .doubleTapLeft, .doubleTapRight:
            return [(0, "Voice Control"), (1, "Play / Pause"), (2, "Next Track"), (3, "Previous Track"), (4, "Off")]
        case .longPressLeft, .longPressRight:
            return [(0, "Off"), (1, "ANC ↔ Transparency"), (2, "ANC → Off → Transparency"),
                    (3, "Off → Transparency → Adaptive"), (11, "Cycle all 4 modes")]
        case .tripleTapLeft, .tripleTapRight:
            return [(0, "Off"), (1, "ANC ↔ Transparency"), (2, "ANC → Off → Transparency")]
        case .fiveTapLeft, .fiveTapRight: return [(0, "Off"), (1, "Toggle Game Mode")]
        case .headTracking: return [(1, "Off"), (2, "Head Tracked"), (3, "Fixed")]
        case .multipoint: return [(1, "On"), (2, "Off")]
        case .popup: return [(0, "Show popup"), (1, "Hide popup")]
        case .earDetection, .gameMode, .windNoise: return [(0, "Off"), (1, "On")]
        case .eqPreset: return []
        }
    }

    public var label: String {
        switch self {
        case .earDetection: return "In-Ear Detection"
        case .popup: return "iOS Connect Popup"
        case .doubleTapLeft: return "Double-tap (L)"
        case .doubleTapRight: return "Double-tap (R)"
        case .longPressLeft: return "Press & hold (L)"
        case .longPressRight: return "Press & hold (R)"
        case .ancScene: return "ANC scene"
        case .ancMode: return "Noise Control"
        case .eqPreset: return "EQ preset"
        case .gameMode: return "Game Mode"
        case .tripleTapLeft: return "Triple-tap (L)"
        case .tripleTapRight: return "Triple-tap (R)"
        case .fiveTapLeft: return "Five taps (L)"
        case .fiveTapRight: return "Five taps (R)"
        case .windNoise: return "Wind Noise Reduction"
        case .headTracking: return "Spatial Audio · Head Tracking"
        case .multipoint: return "Multipoint"
        }
    }
}

/// EQ preset byte: low nibble = index, high nibble = preset count (3 when zero).
public struct YFYEqPreset: Equatable, Sendable {
    public var index: Int
    public var count: Int
    public init(byte: UInt8) {
        index = Int(byte & 0x0F)
        let c = Int(byte >> 4)
        count = c == 0 ? 3 : c
    }
}

public enum YFY {
    public static func checkDeviceRequest() -> RaceFrame {
        .request(RaceCommand.vendor, [YFYSubcommand.checkDevice.rawValue] + Array("DEVICE".utf8))
    }

    public static func readSettingsRequest() -> RaceFrame {
        .request(RaceCommand.vendor, [YFYSubcommand.readSettings.rawValue])
    }

    /// New-protocol write: 0F id 00 00 value(u16 LE).
    public static func writeSettingRequest(id: UInt8, value: UInt16) -> RaceFrame {
        .request(RaceCommand.vendor, [YFYSubcommand.writeSetting.rawValue, id, 0x00, 0x00] + [UInt8](uint16LE: value))
    }

    /// Legacy write: the whole array read back, byte 0 = 0x0B, byte [id] changed, at least 38 bytes.
    public static func legacyWriteRequest(snapshot: YFYSettingsSnapshot, id: UInt8, value: UInt8) -> RaceFrame {
        var p = snapshot.raw
        if p.count < 38 { p += [UInt8](repeating: 0xFF, count: 38 - p.count) }
        p[0] = YFYSubcommand.legacyWrite.rawValue
        p[Int(id)] = value
        return .request(RaceCommand.vendor, p)
    }

    /// Write acknowledgement: 0F id status ... ; status 0 = accepted.
    public static func writeAccepted(_ response: RaceFrame, id: UInt8) -> Bool {
        let p = response.payload
        guard p.count >= 3, p[0] == YFYSubcommand.writeSetting.rawValue, p[1] == id else { return false }
        return p[2] == 0
    }

    public static func nvkeyReadRequest(_ key: UInt16, maxLength: UInt16 = 64) -> RaceFrame {
        .request(RaceCommand.nvkeyRead, [UInt8](uint16LE: key) + [UInt8](uint16LE: maxLength))
    }

    /// Response: [len u16 LE][data].
    public static func nvkeyData(_ response: RaceFrame) -> [UInt8]? {
        let p = response.payload
        guard let len = p.uint16LE(at: 0), p.count >= 2 + Int(len) else { return nil }
        return Array(p[2..<(2 + Int(len))])
    }

    public static func nvkeyWriteRequest(_ key: UInt16, data: [UInt8]) -> RaceFrame {
        .request(RaceCommand.nvkeyWrite, [UInt8](uint16LE: key) + data)
    }

    /// Device names are raw UTF-8, 1...32 bytes, no terminating NUL.
    public static func encodeName(_ name: String) -> [UInt8]? {
        let b = Array(name.utf8)
        guard (1...32).contains(b.count), !b.contains(0) else { return nil }
        return b
    }

    public static func decodeText(_ data: [UInt8]) -> String {
        let trimmed = data.prefix { $0 != 0 }
        return String(decoding: trimmed, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 0x0D00 answer: pairs [type, id]; the partner is the pair of type 5.
    public static func partner(fromQuery response: RaceFrame) -> (type: UInt8, id: UInt8)? {
        let p = response.payload
        var i = 0
        while i + 1 < p.count {
            if p[i] == 5 { return (p[i], p[i + 1]) }
            i += 2
        }
        return nil
    }

    public static func relayRequest(partner: (type: UInt8, id: UInt8), inner: RaceFrame) -> RaceFrame {
        .request(RaceCommand.partnerRelay, [partner.type, partner.id] + inner.encoded())
    }

    /// Relay success arrives as an indication: [type, id, 05, 5B, len lo, len hi, cmd lo, cmd hi, ...].
    public static func relayedResponse(_ indication: RaceFrame) -> RaceFrame? {
        guard indication.command == RaceCommand.partnerRelay, indication.payload.count >= 8 else { return nil }
        var parser = RaceStreamParser()
        return parser.feed(Array(indication.payload.dropFirst(2))).first
    }
}
