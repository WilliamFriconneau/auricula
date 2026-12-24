// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum NothingCommand {
    public static let readBattery: UInt16 = 0xC007
    public static let readANC: UInt16 = 0xC01E
    public static let writeANC: UInt16 = 0xF00F
    public static let readEQ: UInt16 = 0xC01F
    public static let writeEQ: UInt16 = 0xF010
    public static let readListeningMode: UInt16 = 0xC050
    public static let writeListeningMode: UInt16 = 0xF01D
    public static let readInEar: UInt16 = 0xC00E
    public static let writeInEar: UInt16 = 0xF004
    public static let readLowLatency: UInt16 = 0xC041
    public static let writeLowLatency: UInt16 = 0xF040
    public static let readFirmware: UInt16 = 0xC042

    public static let batteryNotification: UInt16 = 0xE001
    public static let ancNotifications: Set<UInt16> = [0xE003, 0x6003]

    /// Commands Auricula may send. Everything else is refused.
    public static let allowed: Set<UInt16> = [
        readBattery, readANC, writeANC, readEQ, writeEQ, readListeningMode, writeListeningMode,
        readInEar, writeInEar, readLowLatency, writeLowLatency, readFirmware,
    ]

    public static func isWrite(_ command: UInt16) -> Bool { command & 0xF000 == 0xF000 }

    /// The read that must have succeeded before a given write.
    public static func requiredRead(for write: UInt16) -> UInt16? {
        switch write {
        case writeANC: return readANC
        case writeEQ: return readEQ
        case writeListeningMode: return readListeningMode
        case writeInEar: return readInEar
        case writeLowLatency: return readLowLatency
        default: return nil
        }
    }
}

public enum NothingANCMode: UInt8, CaseIterable, Sendable {
    case high = 1, mid = 2, low = 3, adaptive = 4, off = 5, transparency = 7

    public var label: String {
        switch self {
        case .high: return "Strong noise cancelling"
        case .mid: return "Medium noise cancelling"
        case .low: return "Light noise cancelling"
        case .adaptive: return "Adaptive noise cancelling"
        case .off: return "Off"
        case .transparency: return "Transparency"
        }
    }
}

/// Simplified state for display.
public enum NothingANCState: Equatable, Sendable {
    case off, transparency, anc(level: UInt8)
}

public struct NothingBatteryEntry: Equatable, Sendable {
    public enum Part: UInt8, Sendable { case left = 2, right = 3, caseBox = 4, single = 6 }
    public var part: Part?
    public var rawId: UInt8
    public var percent: Int
    public var charging: Bool
}

public enum NothingDecode {
    /// True unless a setting answer cannot be decoded.
    public static func isReadable(_ command: UInt16, _ p: [UInt8]) -> Bool {
        switch command {
        case NothingCommand.readANC: return anc(p, previous: nil) != nil
        case NothingCommand.readEQ, NothingCommand.readListeningMode, NothingCommand.readLowLatency: return !p.isEmpty
        case NothingCommand.readInEar: return inEar(p) != nil
        default: return true
        }
    }

    /// P[0] = n, then n x [id, level]; level & 0x7F = %, bit 0x80 = charging.
    public static func battery(_ p: [UInt8]) -> [NothingBatteryEntry]? {
        guard let n = p.first, p.count >= 1 + Int(n) * 2 else { return nil }
        return (0..<Int(n)).map { i in
            let id = p[1 + i * 2], lv = p[2 + i * 2]
            return NothingBatteryEntry(part: .init(rawValue: id), rawId: id, percent: Int(lv & 0x7F), charging: lv & 0x80 != 0)
        }
    }

    /// Triplets [type, value, 0]. Type 1 = mode. Type 2 = intensity only: keep the previous mode.
    public static func anc(_ p: [UInt8], previous: NothingANCState?) -> NothingANCState? {
        var state = previous
        var i = 0
        while i + 1 < p.count {
            let type = p[i], value = p[i + 1]
            if type == 1 {
                switch value {
                case 0, 5: state = .off
                case 7, 0xFE: state = .transparency
                case 1...4: state = .anc(level: value)
                default: break
                }
            }
            i += 3
        }
        return state
    }

    public static func ascii(_ p: [UInt8]) -> String {
        String(decoding: p.prefix { $0 != 0 }, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func lowLatency(_ p: [UInt8]) -> Bool? { p.first.map { $0 == 1 } }
    public static func inEar(_ p: [UInt8]) -> Bool? { p.count > 2 ? p[2] != 0 : nil }
    public static func eqIndex(_ p: [UInt8]) -> UInt8? { p.first }
}

public enum NothingEncode {
    public static func anc(_ mode: NothingANCMode) -> [UInt8] { [0x01, mode.rawValue, 0x00] }
    public static func eq(_ index: UInt8) -> [UInt8] { [index, 0x00] }
    public static func lowLatency(_ on: Bool) -> [UInt8] { [on ? 0x01 : 0x02, 0x00] }
    public static func inEar(_ on: Bool) -> [UInt8] { [0x01, 0x01, on ? 0x01 : 0x00] }
}
