// SPDX-License-Identifier: GPL-3.0-or-later

/// The limit shown under an output in the menu, with the switch that goes with it.
public enum OutputRowLimit: Equatable, Sendable {
    /// Nothing is known about this output yet: nothing is said, no switch.
    case unknown
    /// A screen, or a volume the Mac cannot set: said so, no switch.
    case impossible(screen: Bool)
    case off
    case headphone(targetDB: Double)
    case speaker(percent: Int)
    /// The switch is on but no limit acts.
    case notApplied

    /// `applied` is false when the current output's limit is on but cannot act.
    public static func of(_ output: KnownOutput?, volumeSettable: Bool, applied: Bool) -> OutputRowLimit {
        guard let output else { return .unknown }
        if output.isHeadphone && output.canBeHeadphone {
            guard output.limiterEnabled else { return .off }
            return applied ? .headphone(targetDB: output.targetDB) : .notApplied
        }
        guard output.canTakeSpeakerLimit else { return .impossible(screen: output.kind == .display) }
        guard volumeSettable else { return .impossible(screen: false) }
        guard output.isSpeakerLimited else { return .off }
        return applied ? .speaker(percent: output.speakerPercent) : .notApplied
    }

    /// The position of the switch, nil when there is none.
    public var isOn: Bool? {
        switch self {
        case .unknown, .impossible: return nil
        case .off: return false
        case .headphone, .speaker, .notApplied: return true
        }
    }
}

/// What the line under a headphone that has not taken the level test can truthfully say.
public enum HeadphoneSetupState: Equatable, Sendable {
    /// No limit is acting: only the missing setup is said.
    case notSetUp
    /// The limit acts, on the default level estimate.
    case defaultEstimate
    /// The limit acts, on an estimate already stored for this headphone.
    case testNotDone

    public static func of(_ output: KnownOutput, limit: OutputRowLimit) -> HeadphoneSetupState {
        guard case .headphone = limit else { return .notSetUp }
        return output.calibratedMaxDB == nil ? .defaultEstimate : .testNotDone
    }
}
