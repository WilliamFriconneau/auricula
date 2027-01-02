// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The general settings that follow the user. Permissions, keys and first-launch notes stay on each Mac.
public struct SharedSettings: Codable, Equatable, Sendable {
    public var blockHeadsetMic: Bool
    public var useVolumeCap: Bool
    public var defaultTargetDB: Double
    public var scrollOnIcon: Bool

    public init(_ s: AudioSettings) {
        blockHeadsetMic = s.blockHeadsetMic
        useVolumeCap = s.useVolumeCap
        defaultTargetDB = s.defaultTargetDB
        scrollOnIcon = s.scrollOnIcon
    }
}

/// The content of the synced file. No password, no token, and audiograms only when asked for.
public struct SyncDocument: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var version = SyncDocument.currentVersion
    public var shared: SharedSettings
    public var sharedModifiedAt: Date?
    public var calibrationReference: DeviceKey?
    public var calibrationReferenceModifiedAt: Date?
    public var outputs: [KnownOutput]
    public var declined: [DeviceKey]
    public var differentHeadphones: [DeviceKey]?
    public var removed: [DeviceKey: Date]

    public init(_ store: SettingsStore, includeAudiograms: Bool) {
        shared = SharedSettings(store.global)
        sharedModifiedAt = store.globalModifiedAt
        calibrationReference = store.calibrationReference
        calibrationReferenceModifiedAt = store.calibrationReferenceModifiedAt
        // Built-in outputs belong to their Mac.
        // Sorted, so that two Macs write the same file for the same content.
        outputs = store.outputs.filter { $0.kind != .builtIn }.sorted { $0.key.rawValue < $1.key.rawValue }.map {
            var o = $0
            if !includeAudiograms { o.audiograms = nil }
            return o
        }
        let kept = outputs
        declined = store.declined.filter { key in kept.contains { $0.key == key } }
            .sorted { $0.rawValue < $1.rawValue }
        let different = (store.differentHeadphones ?? []).filter { key in kept.contains { $0.key == key } }
        differentHeadphones = different.isEmpty ? nil : different.sorted { $0.rawValue < $1.rawValue }
        removed = store.removedOutputs ?? [:]
    }
}

/// A change from another Mac that would protect less: it waits for the user's answer.
public enum LooserChange: Codable, Equatable, Sendable {
    case output(KnownOutput)
    case removal(DeviceKey, Date)
    case sharedLimit(Double)
}

public struct SyncResult: Equatable, Sendable {
    public var store: SettingsStore
    public var pending: [LooserChange]
}

extension KnownOutput {
    /// Whether the user set anything for this output, as opposed to it having only been seen.
    func hasChoice(declined: Bool) -> Bool {
        declined || isHeadphone || speakerLimitOn != nil || calibratedMaxDB != nil || audiograms != nil || equalizer != nil || equalizerOn != nil
    }

    /// Whether `other`, used instead of this output, would protect less in any way.
    public func isLooser(_ other: KnownOutput) -> Bool {
        if isLimited {
            if !other.isLimited || other.targetDB > targetDB { return true }
            if (other.calibratedMaxDB ?? AudioSettings.defaultCalibration)
                < (calibratedMaxDB ?? AudioSettings.defaultCalibration) { return true }
        }
        if isSpeakerLimited && (!other.isSpeakerLimited || other.speakerPercent > speakerPercent) { return true }
        return false
    }

    /// The other output's values, with every protection of this one kept.
    fileprivate func keepingProtection(over other: KnownOutput) -> KnownOutput {
        var o = other
        if isLimited {
            o.isHeadphone = true
            if headphoneOnScreen == true { o.headphoneOnScreen = true }
            o.limiterEnabled = true
            o.targetDB = other.isLimited ? min(targetDB, other.targetDB) : targetDB
            let mine = calibratedMaxDB ?? AudioSettings.defaultCalibration
            let theirs = other.calibratedMaxDB ?? AudioSettings.defaultCalibration
            if mine > theirs { o.calibratedMaxDB = calibratedMaxDB ?? mine }
        }
        if isSpeakerLimited {
            o.speakerLimitOn = true
            o.speakerMaxPercent = other.isSpeakerLimited ? min(speakerPercent, other.speakerPercent) : speakerPercent
        }
        return o
    }
}

extension SyncDocument {
    /// Same content, leaving aside what each Mac sees for itself (name, last seen).
    func sameSettings(as other: SyncDocument) -> Bool {
        func bare(_ d: SyncDocument) -> SyncDocument {
            var d = d
            for i in d.outputs.indices { d.outputs[i].name = ""; d.outputs[i].lastSeen = .distantPast }
            return d
        }
        return bare(self) == bare(other)
    }
}

extension SettingsStore {
    /// "Restore": the values kept before the last write. The user confirmed, so looser values apply.
    public func restoring(_ document: SyncDocument) -> SettingsStore {
        var s = self
        for var old in document.outputs {
            if let i = s.outputs.firstIndex(where: { $0.key == old.key }) {
                old.audiograms = s.outputs[i].audiograms
                old.lastSeen = s.outputs[i].lastSeen
                s.outputs[i] = old.keepingEqualizer(of: s.outputs[i])
            } else {
                s.outputs.append(old)
            }
            s.removedOutputs?[old.key] = nil
            s.declined.removeAll { $0 == old.key }
            if document.declined.contains(old.key) { s.declined.append(old.key) }
        }
        s.global.blockHeadsetMic = document.shared.blockHeadsetMic
        s.global.useVolumeCap = document.shared.useVolumeCap
        s.global.scrollOnIcon = document.shared.scrollOnIcon
        s.global.defaultTargetDB = document.shared.defaultTargetDB
        return s
    }

    /// Merges what another Mac wrote, element by element: the newest change wins, a removal does
    /// not come back, audiograms add up, and nothing gets less protective without an answer.
    public func merging(_ other: SyncDocument, includeAudiograms: Bool) -> SyncResult {
        var s = self
        var pending: [LooserChange] = []
        var removed = removedOutputs ?? [:]
        for (key, date) in other.removed where date > (removed[key] ?? .distantPast) { removed[key] = date }

        for theirs in other.outputs where theirs.kind != .builtIn {
            var theirs = theirs
            if !includeAudiograms { theirs.audiograms = nil }
            let theirDate = theirs.modifiedAt ?? .distantPast
            guard let i = s.outputs.firstIndex(where: { $0.key == theirs.key }) else {
                if theirDate > (removed[theirs.key] ?? .distantPast) || removed[theirs.key] == nil {
                    s.outputs.append(theirs)
                    if other.declined.contains(theirs.key) { s.declined.append(theirs.key) }
                }
                continue
            }
            let mine = s.outputs[i]
            var winner = mine
            // Settings made before dates existed win over an entry nobody has touched.
            let onlyTheyChose = mine.modifiedAt == nil && !mine.hasChoice(declined: declined.contains(mine.key))
                && theirs.hasChoice(declined: other.declined.contains(theirs.key))
            if theirDate > (mine.modifiedAt ?? .distantPast) || onlyTheyChose {
                if mine.isLooser(theirs) { pending.append(.output(theirs)) }
                winner = mine.keepingProtection(over: theirs).keepingEqualizer(of: mine)
                s.declined.removeAll { $0 == mine.key }
                if other.declined.contains(mine.key) { s.declined.append(mine.key) }
            }
            var all = Dictionary((mine.audiograms ?? []).map { ($0.id, $0) }) { a, _ in a }
            for a in theirs.audiograms ?? [] where all[a.id] == nil || a.deletedAt != nil { all[a.id] = a }
            winner.audiograms = all.isEmpty ? nil : all.values.sorted { $0.date < $1.date }
            winner.lastSeen = max(mine.lastSeen, theirs.lastSeen)
            s.outputs[i] = winner
        }

        for (key, date) in removed {
            guard let o = s.output(key), date > (o.modifiedAt ?? .distantPast) else { continue }
            if o.isLimited || o.isSpeakerLimited { pending.append(.removal(key, date)) } else { s.forget(key) }
        }
        s.removedOutputs = removed.isEmpty ? nil : removed
        // An answer given on either Mac holds for both.
        let different = Set((differentHeadphones ?? []) + (other.differentHeadphones ?? []))
            .filter { s.output($0) != nil }
        s.differentHeadphones = different.isEmpty ? nil : different.sorted { $0.rawValue < $1.rawValue }

        // Values chosen before dates existed win over defaults nobody has touched.
        func dated(_ date: Date?, _ values: SharedSettings) -> Date {
            date ?? (values == SharedSettings(AudioSettings()) ? .distantPast : Date(timeIntervalSince1970: 0))
        }
        let theirSharedDate = dated(other.sharedModifiedAt, other.shared)
        if theirSharedDate > dated(globalModifiedAt, SharedSettings(global)) {
            s.global.blockHeadsetMic = other.shared.blockHeadsetMic
            s.global.useVolumeCap = other.shared.useVolumeCap
            s.global.scrollOnIcon = other.shared.scrollOnIcon
            if other.shared.defaultTargetDB > global.defaultTargetDB {
                pending.append(.sharedLimit(other.shared.defaultTargetDB))
            } else {
                s.global.defaultTargetDB = other.shared.defaultTargetDB
            }
            // Dated even when the file had none, so that a refused limit is not asked about again.
            s.globalModifiedAt = theirSharedDate
        }
        if (other.calibrationReferenceModifiedAt ?? .distantPast) > (calibrationReferenceModifiedAt ?? .distantPast) {
            s.calibrationReference = other.calibrationReference
            s.calibrationReferenceModifiedAt = other.calibrationReferenceModifiedAt
        }
        return SyncResult(store: s, pending: pending)
    }

    /// The user accepted a looser change made on another Mac.
    public mutating func accept(_ change: LooserChange) {
        switch change {
        case .output(let theirs):
            guard let i = outputs.firstIndex(where: { $0.key == theirs.key }) else { return }
            var o = theirs.keepingEqualizer(of: outputs[i])
            o.audiograms = outputs[i].audiograms
            outputs[i] = o
        case .removal(let key, _): forget(key)
        case .sharedLimit(let value): global.defaultTargetDB = value
        }
    }

    /// A headphone under another identifier that carries the same name: the app asks "is it the same?".
    public func sameHeadphoneCandidate(for key: DeviceKey) -> KnownOutput? {
        guard let new = output(key), new.canBeHeadphone, !new.isHeadphone, !declined.contains(key),
              differentHeadphones?.contains(key) != true else { return nil }
        return outputs.first { $0.key != key && $0.name == new.name && $0.isHeadphone }
    }

    /// The user answered "no, another headphone": the question is not asked again.
    public mutating func rejectSameHeadphone(for key: DeviceKey) {
        guard differentHeadphones?.contains(key) != true else { return }
        differentHeadphones = ((differentHeadphones ?? []) + [key]).sorted { $0.rawValue < $1.rawValue }
    }

    /// The user answered "yes, it is the same": the settings are copied.
    public mutating func adopt(_ other: DeviceKey, for key: DeviceKey) {
        guard let from = output(other), let i = outputs.firstIndex(where: { $0.key == key }) else { return }
        var copy = from
        copy.key = key
        copy.lastSeen = outputs[i].lastSeen
        outputs[i] = copy
    }
}
