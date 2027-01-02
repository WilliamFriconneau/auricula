// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Settings that apply to the whole app.
public struct AudioSettings: Codable, Equatable, Sendable {
    /// Never let the headphone's own microphone become the default input.
    public var blockHeadsetMic: Bool = true
    /// Estimated dB SPL of a full-scale signal at 100 % volume (user calibration).
    public var calibratedMaxDB: Double = 100
    /// Use the volume cap ("Simple") instead of the signal limiter ("Precise").
    public var useVolumeCap: Bool = false
    /// Limit proposed to an output when the user marks it as a headphone.
    public var defaultTargetDB: Double = 80
    /// Input the user picked themselves in the Auricula interface: the headset-microphone
    /// blocker leaves it alone and reports the contradiction instead of undoing the choice.
    public var explicitInputUID: String?
    /// Use the hardware volume keys to control a display's DDC/CI volume.
    public var keyboardControlForDisplays: Bool = false
    /// The first-launch help about replacing the system Sound button has been shown.
    public var appleSoundHintShown: Bool = false
    /// The user switched the keyboard keys off: a permission must not switch them back on.
    public var keyboardOptedOut: Bool = false
    /// The first-launch permissions window has been shown.
    public var permissionsIntroShown: Bool = false
    /// Scrolling over the menu bar icon changes the volume.
    public var scrollOnIcon: Bool = true

    public init() {}

    public static let targetRange: ClosedRange<Double> = 60...110
    public static let calibrationRange: ClosedRange<Double> = 70...130
    /// Estimate for a headphone nobody has adjusted.
    public static let defaultCalibration = 100.0

    private enum CodingKeys: String, CodingKey {
        case blockHeadsetMic, calibratedMaxDB, useVolumeCap, defaultTargetDB
        case explicitInputUID, keyboardControlForDisplays, appleSoundHintShown, scrollOnIcon
        case keyboardOptedOut, permissionsIntroShown
    }

    /// Reads fields one by one, so data written by a version that did not know the newest
    /// fields still decodes, with their default values.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        blockHeadsetMic = try c.decodeIfPresent(Bool.self, forKey: .blockHeadsetMic) ?? true
        calibratedMaxDB = try c.decodeIfPresent(Double.self, forKey: .calibratedMaxDB) ?? 100
        useVolumeCap = try c.decodeIfPresent(Bool.self, forKey: .useVolumeCap) ?? false
        defaultTargetDB = try c.decodeIfPresent(Double.self, forKey: .defaultTargetDB) ?? 80
        explicitInputUID = try c.decodeIfPresent(String.self, forKey: .explicitInputUID)
        keyboardControlForDisplays = try c.decodeIfPresent(Bool.self, forKey: .keyboardControlForDisplays) ?? false
        appleSoundHintShown = try c.decodeIfPresent(Bool.self, forKey: .appleSoundHintShown) ?? false
        keyboardOptedOut = try c.decodeIfPresent(Bool.self, forKey: .keyboardOptedOut) ?? false
        permissionsIntroShown = try c.decodeIfPresent(Bool.self, forKey: .permissionsIntroShown) ?? false
        scrollOnIcon = try c.decodeIfPresent(Bool.self, forKey: .scrollOnIcon) ?? true
    }
}

/// An audio output the app has already seen. Stored only on this Mac.
public struct KnownOutput: Codable, Equatable, Sendable, Identifiable {
    public var key: DeviceKey
    public var name: String
    public var kind: OutputTransport
    /// The user marked this output as a headphone.
    public var isHeadphone: Bool
    public var limiterEnabled: Bool
    public var targetDB: Double
    public var lastSeen: Date
    /// Volume maximum for a speaker. Optional so that data written before these fields still decodes.
    public var speakerLimitOn: Bool?
    public var speakerMaxPercent: Int?
    /// Level this headphone reaches at full volume, nil while nobody has adjusted it.
    public var calibratedMaxDB: Double?
    /// True when this output keeps a limit of its own instead of following the shared one.
    public var ownTargetDB: Bool?
    /// Every threshold run of this headphone, oldest first. Nil until one is recorded.
    public var audiograms: [Audiogram]?
    /// The user said a headphone is plugged into this screen. Nil for every other output.
    public var headphoneOnScreen: Bool?
    /// The quick level test was proposed for this headphone and turned down: it stays available
    /// in the Outputs pane, and is never mandatory.
    public var thresholdOfferDeclined: Bool?
    /// Equalizer curve of this output. Nil while none was ever set: an earlier version writes nil,
    /// so a flat curve, not nil, is what "reset" records.
    public var equalizer: EqualizerCurve?
    /// The equalizer is off unless the user switched it on.
    public var equalizerOn: Bool?
    /// Last change of a setting of this output (not of `lastSeen`), see `SettingsStore.stamp`.
    public var modifiedAt: Date?

    public var latestAudiogram: Audiogram? {
        (audiograms ?? []).filter { $0.deletedAt == nil }.max { $0.date < $1.date }
    }

    public var id: DeviceKey { key }

    public init(key: DeviceKey, name: String, kind: OutputTransport, isHeadphone: Bool = false,
                limiterEnabled: Bool = false, targetDB: Double = 80, lastSeen: Date = Date()) {
        self.key = key
        self.name = name
        self.kind = kind
        self.isHeadphone = isHeadphone
        self.limiterEnabled = limiterEnabled
        self.targetDB = targetDB
        self.lastSeen = lastSeen
    }

    /// Whether this output can be a headphone at all: never speakers or virtual devices, and a
    /// screen only once the user has said a headphone is plugged into it.
    public var canBeHeadphone: Bool {
        OutputDevicePolicy.shouldAct(name: name, transport: kind) || (kind == .display && headphoneOnScreen == true)
    }

    /// The one rule that decides whether the limiter acts.
    public var isLimited: Bool { isHeadphone && limiterEnabled && canBeHeadphone }

    public static let speakerPercentRange: ClosedRange<Int> = 10...100
    public static let defaultSpeakerPercent = 60

    /// Every output that is not marked as a headphone can take a volume maximum, except a screen,
    /// whose volume belongs to the screen itself. Whether the Mac can set the volume is only known
    /// for a connected device.
    public var canTakeSpeakerLimit: Bool { !isHeadphone && kind != .display }

    public var isSpeakerLimited: Bool { canTakeSpeakerLimit && speakerLimitOn == true }

    public var speakerPercent: Int { speakerMaxPercent ?? KnownOutput.defaultSpeakerPercent }

    /// An entry written without any equalizer does not erase the one already here.
    func keepingEqualizer(of other: KnownOutput) -> KnownOutput {
        guard equalizer == nil, equalizerOn == nil else { return self }
        var o = self
        o.equalizer = other.equalizer
        o.equalizerOn = other.equalizerOn
        return o
    }
}

/// What the limiter must do for the active output.
public struct LimiterPlan: Equatable, Sendable {
    public init(targetDB: Double, calibratedMaxDB: Double, useVolumeCap: Bool, speakerScalar: Float? = nil,
                screen: Bool = false) {
        self.screen = screen
        self.speakerScalar = speakerScalar
        self.targetDB = targetDB
        self.calibratedMaxDB = calibratedMaxDB
        self.useVolumeCap = useVolumeCap
    }

    public var targetDB: Double
    public var calibratedMaxDB: Double
    public var useVolumeCap: Bool
    /// Set for a speaker: the highest volume slider position. No dB estimate is involved.
    public var speakerScalar: Float?
    /// A headphone plugged into a screen: only the signal is limited, the screen's volume is
    /// never written through the Mac.
    public var screen: Bool
}

/// What the menu shows for the current output.
public enum OutputState: Equatable, Sendable {
    case noOutput
    /// Marked as a headphone: the limiter controls are shown.
    case limited(KnownOutput)
    /// Could be a headphone, not marked yet: "no limit" plus the "is it a headphone?" question.
    case question(KnownOutput)
    /// Never limited (speakers, displays, virtual) or refused by the user: "no limit" only.
    case noLimit
}

public struct SettingsStore: Codable, Equatable, Sendable {
    public static let currentSchema = 2

    public var schema: Int = SettingsStore.currentSchema
    /// Set once the former global calibration has been copied to the outputs known then.
    public var calibrationSplit: Bool? = true
    /// Set once the limits that differed from the shared one have been marked as exceptions.
    public var sharedLimitSplit: Bool? = true
    /// The headphone the others are compared with.
    public var calibrationReference: DeviceKey?
    public var calibrationReferenceModifiedAt: Date?
    public var globalModifiedAt: Date?
    /// Outputs removed by the user, with the date, so that a later sync does not bring them back.
    public var removedOutputs: [DeviceKey: Date]?
    public var global = AudioSettings()
    public var outputs: [KnownOutput] = []
    /// Outputs for which the user answered "no" to the first-connection question.
    public var declined: [DeviceKey] = []
    /// Outputs the user said are not a headphone already known under another identifier. Nil until
    /// such an answer: data written before this field still decodes.
    public var differentHeadphones: [DeviceKey]?
    /// Set by the migration from a version before 0.1.2 that had no per-device entry: those versions
    /// treated every wireless headphone as a headphone, so the first one seen after the update keeps
    /// that status. Cleared once used.
    public var legacyHeadphone: LegacyHeadphoneAdoption?

    public init() {}

    public func output(_ key: DeviceKey) -> KnownOutput? { outputs.first { $0.key == key } }

    /// Records an output that is present now. A new output is never a headphone until the user says so,
    /// except the first wireless headphone seen after a migration (see `legacyHeadphone`).
    public mutating func noteSeen(key: DeviceKey, name: String, kind: OutputTransport, now: Date = Date()) {
        if let i = outputs.firstIndex(where: { $0.key == key }) {
            outputs[i].name = name
            outputs[i].kind = kind
            outputs[i].lastSeen = now
        } else if let adopt = legacyHeadphone, kind == .bluetooth || kind == .bluetoothLE,
                  OutputDevicePolicy.shouldAct(name: name, transport: kind) {
            outputs.append(KnownOutput(key: key, name: name, kind: kind, isHeadphone: true,
                                       limiterEnabled: adopt.limiterEnabled, targetDB: adopt.targetDB, lastSeen: now))
            outputs[outputs.count - 1].calibratedMaxDB = formerCalibration
            legacyHeadphone = nil
        } else {
            outputs.append(KnownOutput(key: key, name: name, kind: kind, isHeadphone: false,
                                       limiterEnabled: false, targetDB: global.defaultTargetDB, lastSeen: now))
        }
    }

    /// Marks or unmarks an output as a headphone. Marking a never-limited output switches its limiter on
    /// with the default limit.
    public mutating func setHeadphone(_ key: DeviceKey, _ value: Bool) {
        guard let i = outputs.firstIndex(where: { $0.key == key }) else { return }
        if value {
            guard outputs[i].canBeHeadphone else { return }
            if outputs[i].ownTargetDB != true { outputs[i].targetDB = global.defaultTargetDB }
            outputs[i].limiterEnabled = true
        }
        outputs[i].isHeadphone = value
        // Unticking is an answer too: the first-connection question is not asked again.
        declined.removeAll { $0 == key }
        // A screen is never asked about, so there is no refusal to remember.
        if !value && outputs[i].kind != .display { declined.append(key) }
    }

    /// The only way a screen becomes a headphone output: the user says one is plugged into it.
    public mutating func setScreenHeadphone(_ key: DeviceKey, _ value: Bool) {
        guard let i = outputs.firstIndex(where: { $0.key == key }), outputs[i].kind == .display else { return }
        outputs[i].headphoneOnScreen = value ? true : nil
        setHeadphone(key, value)
    }

    /// Answer to the first-connection question: "yes" marks the output as a headphone, "no" remembers the refusal.
    public mutating func answer(_ key: DeviceKey, isHeadphone: Bool) {
        if isHeadphone { setHeadphone(key, true) } else if output(key) != nil { decline(key) }
    }

    public mutating func setLimiter(_ key: DeviceKey, _ value: Bool) {
        guard let i = outputs.firstIndex(where: { $0.key == key }) else { return }
        outputs[i].limiterEnabled = value
    }

    public mutating func setTarget(_ key: DeviceKey, _ value: Double) {
        guard let i = outputs.firstIndex(where: { $0.key == key }) else { return }
        outputs[i].targetDB = SettingsStore.clampedTarget(value)
        outputs[i].ownTargetDB = true
    }

    /// Changes the shared limit: every output without a limit of its own follows it.
    public mutating func setSharedTarget(_ value: Double) {
        global.defaultTargetDB = SettingsStore.clampedTarget(value)
        for i in outputs.indices where outputs[i].ownTargetDB != true {
            outputs[i].targetDB = global.defaultTargetDB
        }
    }

    /// Drops the limit of its own: the output follows the shared one again.
    public mutating func useSharedTarget(_ key: DeviceKey) {
        guard let i = outputs.firstIndex(where: { $0.key == key }) else { return }
        outputs[i].ownTargetDB = nil
        outputs[i].targetDB = global.defaultTargetDB
    }

    private static func clampedTarget(_ value: Double) -> Double {
        min(max(value, AudioSettings.targetRange.lowerBound), AudioSettings.targetRange.upperBound)
    }

    /// A headphone whose limit differs from the shared one keeps it as its own, so no limit moves
    /// with the update.
    private mutating func splitSharedLimit() {
        guard sharedLimitSplit != true else { return }
        for i in outputs.indices where (outputs[i].isHeadphone || outputs[i].limiterEnabled)
            && outputs[i].targetDB != global.defaultTargetDB {
            outputs[i].ownTargetDB = true
        }
        sharedLimitSplit = true
    }

    public mutating func setSpeakerLimit(_ key: DeviceKey, _ value: Bool) {
        guard let i = outputs.firstIndex(where: { $0.key == key }) else { return }
        if value && !outputs[i].canTakeSpeakerLimit { return }
        outputs[i].speakerLimitOn = value
    }

    public mutating func setSpeakerPercent(_ key: DeviceKey, _ value: Int) {
        guard let i = outputs.firstIndex(where: { $0.key == key }) else { return }
        let range = KnownOutput.speakerPercentRange
        outputs[i].speakerMaxPercent = min(max(value, range.lowerBound), range.upperBound)
    }

    public mutating func setCalibration(_ key: DeviceKey, _ value: Double) {
        guard let i = outputs.firstIndex(where: { $0.key == key }) else { return }
        let range = AudioSettings.calibrationRange
        outputs[i].calibratedMaxDB = min(max(value, range.lowerBound), range.upperBound)
    }

    /// Records a curve without switching the equalizer on. Values are brought inside their ranges.
    public mutating func setEqualizer(_ key: DeviceKey, _ curve: EqualizerCurve) {
        guard let i = outputs.firstIndex(where: { $0.key == key }) else { return }
        outputs[i].equalizer = curve.sanitized()
    }

    public mutating func setEqualizerOn(_ key: DeviceKey, _ value: Bool) {
        guard let i = outputs.firstIndex(where: { $0.key == key }) else { return }
        outputs[i].equalizerOn = value
    }

    /// The curve to apply to this output, nil when the sound must stay as it is. Where the limit is
    /// a volume position (Simple mode, speaker maximum), a boost would pass it: only cuts apply.
    public func activeEqualizer(for key: DeviceKey?) -> EqualizerCurve? {
        guard let key, let o = output(key), o.equalizerOn == true, var curve = o.equalizer?.sanitized() else {
            return nil
        }
        if plan(for: key)?.useVolumeCap == true {
            for i in curve.bands.indices { curve.bands[i].gainDB = min(0, curve.bands[i].gainDB) }
        }
        return curve.isFlat ? nil : curve
    }

    /// The global value of earlier versions, nil when it was never changed.
    private var formerCalibration: Double? {
        global.calibratedMaxDB == AudioSettings.defaultCalibration ? nil : global.calibratedMaxDB
    }

    /// Each known output takes the former global value, so no limit moves with the update.
    private mutating func splitCalibration() {
        guard calibrationSplit != true else { return }
        for i in outputs.indices where outputs[i].calibratedMaxDB == nil {
            outputs[i].calibratedMaxDB = formerCalibration
        }
        calibrationSplit = true
    }

    public mutating func decline(_ key: DeviceKey) {
        if !declined.contains(key) { declined.append(key) }
    }

    public mutating func forget(_ key: DeviceKey) {
        outputs.removeAll { $0.key == key }
        declined.removeAll { $0 == key }
        differentHeadphones?.removeAll { $0 == key }
        if calibrationReference == key { calibrationReference = nil }
    }

    /// Whether the user can ask to forget this output: never the current output, nor one that is
    /// always there (speakers, displays and other outputs that can never be a headphone).
    public func canForget(_ key: DeviceKey, current: DeviceKey?) -> Bool {
        guard let o = output(key), key != current else { return false }
        return o.canBeHeadphone && o.kind != .display
    }

    /// What the menu shows for the current output.
    public func state(for key: DeviceKey?) -> OutputState {
        guard let key else { return .noOutput }
        guard let o = output(key) else { return .noLimit }
        if o.isHeadphone && o.canBeHeadphone { return .limited(o) }
        if needsQuestion(key) { return .question(o) }
        return .noLimit
    }

    /// True when the first-connection question should be shown for this output.
    public func needsQuestion(_ key: DeviceKey) -> Bool {
        guard let o = output(key) else { return false }
        return o.canBeHeadphone && !o.isHeadphone && !declined.contains(key)
    }

    /// True when the quick level test should be proposed for this output: a headphone the user
    /// confirmed, whose level nobody has measured yet, and whose proposal was not turned down.
    /// Nothing is ever changed without the user starting the test, and the same test stays
    /// available in the Outputs pane afterwards.
    public func proposesThresholdTest(_ key: DeviceKey) -> Bool {
        guard let o = output(key) else { return false }
        return o.isHeadphone && o.canBeHeadphone && o.latestAudiogram == nil
            && o.thresholdOfferDeclined != true
    }

    /// The user picked "Later": the proposal stops, the test in the Outputs pane does not.
    public mutating func declineThresholdTest(_ key: DeviceKey) {
        guard let i = outputs.firstIndex(where: { $0.key == key }) else { return }
        outputs[i].thresholdOfferDeclined = true
    }

    /// The limiter plan for an output, or nil when the limiter must do nothing.
    public func plan(for key: DeviceKey?) -> LimiterPlan? {
        guard let key, let o = output(key) else { return nil }
        if o.isSpeakerLimited {
            // A speaker is limited as a share of its own volume, and no dB of the person's
            // calibration is passed to it: the estimate is only a placeholder here.
            return LimiterPlan(targetDB: o.targetDB, calibratedMaxDB: AudioSettings.defaultCalibration,
                               useVolumeCap: true, speakerScalar: Float(o.speakerPercent) / 100)
        }
        guard o.isLimited else { return nil }
        return LimiterPlan(targetDB: o.targetDB, calibratedMaxDB: o.calibratedMaxDB ?? AudioSettings.defaultCalibration,
                           useVolumeCap: o.kind != .display && global.useVolumeCap, screen: o.kind == .display)
    }

    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        // Earlier versions only read the global value: give them the most protective one (the
        // highest), so going back never raises a limit.
        var copy = self
        if let highest = outputs.filter(\.isHeadphone)
            .map({ $0.calibratedMaxDB ?? AudioSettings.defaultCalibration }).max() {
            copy.global.calibratedMaxDB = highest
        }
        return try e.encode(copy)
    }

    /// Decodes stored data: the current format, or the format of versions before 0.1.2 (migrated).
    public static func decoded(from data: Data, now: Date = Date()) -> SettingsStore {
        let decoder = JSONDecoder()
        if var s = try? decoder.decode(SettingsStore.self, from: data), s.schema == currentSchema {
            s.splitCalibration()
            s.splitSharedLimit()
            return s
        }
        if let old = try? decoder.decode(LegacySettingsStore.self, from: data) { return old.migrated(now: now) }
        return SettingsStore()
    }
}

// MARK: - Migration from the "global + per-device override" format (before 0.1.2)

public struct LegacyAudioSettings: Codable, Equatable, Sendable {
    public var blockHeadsetMic = true
    public var limiterEnabled = false
    public var targetDB = 85.0
    public var calibratedMaxDB = 100.0
    public var useVolumeCap = false
    public init() {}
}

public struct LegacyOverride: Codable, Equatable, Sendable {
    public var blockHeadsetMic: Bool?
    public var limiterEnabled: Bool?
    public var targetDB: Double?
    public var calibratedMaxDB: Double?
    public var useVolumeCap: Bool?
    public init() {}
}

public struct LegacySettingsStore: Codable, Equatable, Sendable {
    public var global = LegacyAudioSettings()
    public var overrides: [DeviceKey: LegacyOverride] = [:]
    public var names: [DeviceKey: String] = [:]
    public init() {}

    /// Keys that had an override become known outputs, marked as headphones, with their values.
    /// Without any override, the first wireless headphone seen afterwards is marked (see
    /// `SettingsStore.legacyHeadphone`). Every other output starts unmarked.
    public func migrated(now: Date) -> SettingsStore {
        var s = SettingsStore()
        s.global.blockHeadsetMic = global.blockHeadsetMic
        s.global.calibratedMaxDB = global.calibratedMaxDB
        s.global.useVolumeCap = global.useVolumeCap
        s.global.defaultTargetDB = min(max(global.targetDB, AudioSettings.targetRange.lowerBound),
                                       AudioSettings.targetRange.upperBound)
        for (key, o) in overrides.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            let kind: OutputTransport = key.rawValue.hasPrefix("bt:") ? .bluetooth : .unknown
            s.outputs.append(KnownOutput(key: key, name: names[key] ?? "", kind: kind, isHeadphone: true,
                                         limiterEnabled: o.limiterEnabled ?? global.limiterEnabled,
                                         targetDB: o.targetDB ?? global.targetDB, lastSeen: now))
            let calibration = o.calibratedMaxDB ?? global.calibratedMaxDB
            if calibration != AudioSettings.defaultCalibration {
                s.outputs[s.outputs.count - 1].calibratedMaxDB = calibration
            }
        }
        for i in s.outputs.indices where s.outputs[i].targetDB != s.global.defaultTargetDB {
            s.outputs[i].ownTargetDB = true
        }
        if overrides.isEmpty {
            s.legacyHeadphone = LegacyHeadphoneAdoption(limiterEnabled: global.limiterEnabled,
                                                        targetDB: s.global.defaultTargetDB)
        }
        return s
    }
}

/// Limiter values given to the wireless headphone adopted after a migration.
public struct LegacyHeadphoneAdoption: Codable, Equatable, Sendable {
    public var limiterEnabled: Bool
    public var targetDB: Double
    public init(limiterEnabled: Bool, targetDB: Double) {
        self.limiterEnabled = limiterEnabled
        self.targetDB = targetDB
    }
}
