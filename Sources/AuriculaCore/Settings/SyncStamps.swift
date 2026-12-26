// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// One dated result of the quick level test: the quietest gain heard per frequency (Hz).
/// A frequency that was not found is absent. An estimate, not a hearing test.
public struct Audiogram: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var date: Date
    public var gains: [Int: Double]
    /// Set instead of removing the entry, so that a later sync does not bring it back.
    public var deletedAt: Date?

    public init(id: UUID = UUID(), date: Date, gains: [Int: Double]) {
        self.id = id
        self.date = date
        self.gains = gains
    }
}

extension SettingsStore {
    /// Dates what changed since `old`, element by element, and remembers what was removed.
    /// Called in one place for every change, so no setting can forget its date.
    public mutating func stamp(since old: SettingsStore, now: Date = Date()) {
        for i in outputs.indices {
            let key = outputs[i].key
            var before = old.output(key)
            before?.lastSeen = outputs[i].lastSeen
            before?.modifiedAt = outputs[i].modifiedAt
            before?.name = outputs[i].name
            before?.kind = outputs[i].kind
            // Merely seeing an output is not a change the other Macs should take.
            if old.output(key) == nil, !outputs[i].hasChoice(declined: declined.contains(key)) { continue }
            if before != outputs[i] || old.declined.contains(key) != declined.contains(key) {
                outputs[i].modifiedAt = now
            }
        }
        for gone in old.outputs where output(gone.key) == nil {
            removedOutputs = (removedOutputs ?? [:]).merging([gone.key: now]) { _, new in new }
        }
        if old.calibrationReference != calibrationReference { calibrationReferenceModifiedAt = now }
        if SharedSettings(old.global) != SharedSettings(global) { globalModifiedAt = now }
    }
}
