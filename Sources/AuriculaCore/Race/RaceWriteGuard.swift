// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Models whose settings Auricula is allowed to change. Any other project id is read-only.
/// Only project ids named in the public protocol notes are listed. A new model is added
/// here by hand, after its raw CHECK_DEVICE and 0x0A answers have been reviewed.
public struct KnownRaceModel: Equatable, Sendable {
    public var projectId: UInt8
    public var name: String
    public var ancSceneLabels: [String]
}

public enum RaceModelCatalog {
    static let ab1562SceneLabels = ["Traffic", "Indoor", "Meditation"]
    static let yfyAltSceneLabels = ["Traffic", "Original", "Meditation"]

    public static let known: [UInt8: KnownRaceModel] = [
        0x91: KnownRaceModel(projectId: 0x91, name: "YFY project 0x91", ancSceneLabels: yfyAltSceneLabels),
        0x92: KnownRaceModel(projectId: 0x92, name: "YFY project 0x92", ancSceneLabels: yfyAltSceneLabels),
        0xAF: KnownRaceModel(projectId: 0xAF, name: "YFY project 0xAF", ancSceneLabels: ab1562SceneLabels),
    ]

    public static func model(projectId: UInt8) -> KnownRaceModel? { known[projectId] }

    /// Scene labels for display (read-only models included): AB1562x labels by default.
    public static func sceneLabels(projectId: UInt8) -> [String] {
        known[projectId]?.ancSceneLabels ?? ab1562SceneLabels
    }
}

public enum RaceGuardError: UserFacingError, Equatable {
    case noCheckDevice
    case noValidSettingsRead
    case unknownModel(projectId: UInt8)
    case unsupportedSetting(UInt8)
    case capabilityMissing(UserMessage)
    case valueOutOfRange
    case nameNotRead
    case invalidName

    public var message: UserMessage {
        switch self {
        case .noCheckDevice: return "The device has not been identified yet: changes are blocked."
        case .noValidSettingsRead: return "The settings have not been read again since the last change: changes are blocked."
        case .unknownModel(let p): return UserMessage("Unknown model (project %@): read-only.", hex8(p))
        case .unsupportedSetting(let id): return UserMessage("Setting %@ is not supported by this device.", String(id))
        case .capabilityMissing(let why): return why
        case .valueOutOfRange: return "Value out of range."
        case .nameNotRead: return "The current name has not been read: renaming is blocked."
        case .invalidName: return "A name must be 1 to 32 bytes long."
        }
    }
}

public enum RaceWriteMode: Equatable, Sendable { case setting, legacy }

/// Hard rule: no RACE write without a prior valid read. A write needs
/// (1) a valid CHECK_DEVICE answer, (2) a valid 0x0A settings read taken after the
/// previous write, and (3) a project id from `RaceModelCatalog`.
public struct RaceWriteGuard: Sendable {
    public private(set) var device: CheckDeviceInfo?
    public private(set) var snapshot: YFYSettingsSnapshot?
    public private(set) var nameRead = false

    public init() {}

    public mutating func record(checkDevice: CheckDeviceInfo) { device = checkDevice }
    public mutating func record(settings: YFYSettingsSnapshot) { snapshot = settings }
    public mutating func recordNameRead() { nameRead = true }

    /// Every write consumes the read: the next write needs a fresh 0x0A read.
    public mutating func invalidateAfterWrite() {
        snapshot = nil
        nameRead = false
    }

    public mutating func reset() { self = RaceWriteGuard() }

    public var model: KnownRaceModel? { device.flatMap { RaceModelCatalog.model(projectId: $0.projectId) } }

    public var isReadOnly: Bool { model == nil }

    private func baseCheck() throws -> (CheckDeviceInfo, YFYSettingsSnapshot) {
        guard let device else { throw RaceGuardError.noCheckDevice }
        guard let snapshot else { throw RaceGuardError.noValidSettingsRead }
        guard RaceModelCatalog.model(projectId: device.projectId) != nil else {
            throw RaceGuardError.unknownModel(projectId: device.projectId)
        }
        return (device, snapshot)
    }

    public func authorize(_ setting: YFYSetting, value: UInt16) throws -> RaceWriteMode {
        let (device, snapshot) = try baseCheck()
        guard snapshot.isSupported(setting) else { throw RaceGuardError.unsupportedSetting(setting.rawValue) }
        switch setting {
        case .gameMode where !device.flags1.contains(.gameMode):
            throw RaceGuardError.capabilityMissing("The device does not report Game Mode.")
        case .earDetection where device.flags1.contains(.hidesEarDetection):
            throw RaceGuardError.capabilityMissing("The device does not report ear detection.")
        case .fiveTapLeft where !device.flags1.contains(.fiveTaps),
             .fiveTapRight where !device.flags1.contains(.fiveTaps):
            throw RaceGuardError.capabilityMissing("The device does not report five taps.")
        case .windNoise where !device.flags1.contains(.wind):
            throw RaceGuardError.capabilityMissing("The device does not report wind noise reduction.")
        default: break
        }
        guard setting.allowedValues.contains(value) else { throw RaceGuardError.valueOutOfRange }
        if setting == .headTracking {
            // The Studio hides head tracking when the stored value is 0 or 0xFF.
            guard let raw = snapshot[setting.rawValue], (1...3).contains(raw) else {
                throw RaceGuardError.capabilityMissing("The device does not report head tracking.")
            }
        }
        if setting == .eqPreset {
            let count = YFYEqPreset(byte: snapshot[setting.rawValue] ?? 0).count
            guard Int(value) < count else { throw RaceGuardError.valueOutOfRange }
        }
        return device.flags1.contains(.newProtocol) ? .setting : .legacy
    }

    public func authorizeRename(_ name: String) throws -> [UInt8] {
        _ = try baseCheck()
        guard nameRead else { throw RaceGuardError.nameNotRead }
        guard let bytes = YFY.encodeName(name) else { throw RaceGuardError.invalidName }
        return bytes
    }
}
