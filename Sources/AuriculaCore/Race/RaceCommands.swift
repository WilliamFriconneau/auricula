// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The only RACE commands Auricula is able to send. Anything else is refused by
/// `RaceCommandPolicy`, which is the structural guarantee that no firmware-update
/// (FOTA) path exists in this code base.
public enum RaceCommand {
    /// Vendor command of the YFY/TigerBuilder family; the first payload byte is a sub-command.
    public static let vendor: UInt16 = 0x2100
    public static let nvkeyRead: UInt16 = 0x0A00
    public static let nvkeyWrite: UInt16 = 0x0A01
    public static let partnerQuery: UInt16 = 0x0D00
    public static let partnerRelay: UInt16 = 0x0D01
    public static let batteryByRole: UInt16 = 0x0CD6
    public static let sdkVersion: UInt16 = 0x0301
    public static let buildInfo: UInt16 = 0x1E08
}

public enum YFYSubcommand: UInt8, Sendable {
    case checkDevice = 0x09
    case readSettings = 0x0A
    case legacyWrite = 0x0B
    case status = 0x0D
    case writeSetting = 0x0F
}

public enum NVKey {
    public static let firmwareVersion: UInt16 = 0xFC06
    public static let chipName: UInt16 = 0x1002
    public static let model: UInt16 = 0xFB02
    public static let nameClassic: UInt16 = 0xF203
    public static let nameLE: UInt16 = 0xF202
    public static let nameApple: UInt16 = 0x3901
    /// NVKEYs Auricula may write. Only device names. Nothing else is writable.
    public static let writable: Set<UInt16> = [nameClassic]
}

public enum RacePolicyError: Error, Equatable, CustomStringConvertible {
    case commandNotAllowed(UInt16)
    case subcommandNotAllowed(UInt8)
    case nvkeyNotWritable(UInt16)
    case malformed

    public var description: String {
        switch self {
        case .commandNotAllowed(let c): return String(format: "RACE command 0x%04X is not allowed", c)
        case .subcommandNotAllowed(let s): return String(format: "vendor sub-command 0x%02X is not allowed", s)
        case .nvkeyNotWritable(let k): return String(format: "NVKEY 0x%04X is not writable", k)
        case .malformed: return "malformed frame"
        }
    }
}

/// Allow-list of outgoing frames. Checked for every frame, including frames relayed
/// to the partner earbud.
public enum RaceCommandPolicy {
    static let readCommands: Set<UInt16> = [
        RaceCommand.nvkeyRead, RaceCommand.partnerQuery, RaceCommand.batteryByRole,
        RaceCommand.sdkVersion, RaceCommand.buildInfo,
    ]

    /// True if the frame changes device state.
    public static func isWrite(_ frame: RaceFrame) -> Bool {
        switch frame.command {
        case RaceCommand.nvkeyWrite: return true
        case RaceCommand.vendor:
            guard let sub = frame.payload.first else { return false }
            return sub == YFYSubcommand.writeSetting.rawValue || sub == YFYSubcommand.legacyWrite.rawValue
        case RaceCommand.partnerRelay:
            guard let inner = innerFrame(ofRelay: frame) else { return true }
            return isWrite(inner)
        default: return false
        }
    }

    public static func validate(_ frame: RaceFrame) throws {
        guard frame.type == .request else { throw RacePolicyError.malformed }
        switch frame.command {
        case let c where readCommands.contains(c):
            return
        case RaceCommand.vendor:
            guard let sub = frame.payload.first else { throw RacePolicyError.malformed }
            switch sub {
            case YFYSubcommand.checkDevice.rawValue, YFYSubcommand.readSettings.rawValue,
                 YFYSubcommand.writeSetting.rawValue, YFYSubcommand.legacyWrite.rawValue:
                return
            default:
                throw RacePolicyError.subcommandNotAllowed(sub)
            }
        case RaceCommand.nvkeyWrite:
            guard let key = frame.payload.uint16LE(at: 0) else { throw RacePolicyError.malformed }
            guard NVKey.writable.contains(key) else { throw RacePolicyError.nvkeyNotWritable(key) }
        case RaceCommand.partnerRelay:
            guard let inner = innerFrame(ofRelay: frame) else { throw RacePolicyError.malformed }
            guard inner.command != RaceCommand.partnerRelay else { throw RacePolicyError.malformed }
            try validate(inner)
        default:
            throw RacePolicyError.commandNotAllowed(frame.command)
        }
    }

    /// Relay payload: [type, id] + complete inner frame.
    public static func innerFrame(ofRelay frame: RaceFrame) -> RaceFrame? {
        guard frame.command == RaceCommand.partnerRelay, frame.payload.count >= 2 + 6 else { return nil }
        var parser = RaceStreamParser()
        let frames = parser.feed(Array(frame.payload.dropFirst(2)))
        guard frames.count == 1, parser.pendingByteCount == 0 else { return nil }
        return frames[0]
    }
}
