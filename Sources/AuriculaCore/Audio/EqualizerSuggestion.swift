// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// A curve suggested from the level test of one output. A comfort starting point to adjust by ear:
/// not a fitting formula, not a hearing correction. Nothing applies it on its own.
///
/// The method is our own choice: compare each test threshold with the shape of the typical hearing
/// threshold, relative to the same run's 500, 1000 and 2000 Hz, and make up part of the gap by at
/// most `maxChangeDB`. The typical values are the ISO 226:2003 free-field thresholds, copied from
/// https://github.com/IoSR-Surrey/MatlabToolbox (+iosr/+auditory/iso226.m), a secondary source.
/// A headphone is not a free field, so the result is a rough suggestion.
public enum EqualizerSuggestion: Equatable, Sendable {
    /// No level test on this output.
    case noTest
    /// The last test misses a frequency.
    case incompleteTest
    /// The test calls for no change.
    case noChange
    case curve(EqualizerCurve)

    public static let maxChangeDB = 6.0
    static let typicalThresholdDB: [Int: Double] = [250: 11.4, 500: 4.4, 1000: 2.4, 2000: -1.3,
                                                    4000: -5.4, 8000: 12.6]
    /// Test frequencies that decide each band of the equalizer. 100 Hz is not tested: no change.
    static let testedByBand: [[Int]] = [[], [250, 500], [1000], [2000, 4000], [8000]]

    public init(audiogram: Audiogram?) {
        guard let audiogram else { self = .noTest; return }
        var gap: [Int: Double] = [:]
        for f in ThresholdCalibration.frequencies {
            guard let heard = audiogram.gains[f], heard.isFinite, let typical = Self.typicalThresholdDB[f]
            else { self = .incompleteTest; return }
            gap[f] = heard - typical
        }
        let middle = ThresholdCalibration.comparisonFrequencies.map { gap[$0] ?? 0 }.reduce(0, +)
            / Double(ThresholdCalibration.comparisonFrequencies.count)
        let changes = Self.testedByBand.map { tested -> Double in
            guard !tested.isEmpty else { return 0 }
            let mean = tested.map { gap[$0] ?? 0 }.reduce(0, +) / Double(tested.count)
            return min(max(mean - middle, -Self.maxChangeDB), Self.maxChangeDB).rounded()
        }
        self = changes.allSatisfy { $0 == 0 } ? .noChange : .curve(.comfort(gains: changes))
    }
}

extension EqualizerCurve {
    /// The five fixed bands of the equalizer screen, lowest first.
    public static let comfortBands: [(kind: EqualizerBand.Kind, frequency: Double)] = [
        (.lowShelf, 100), (.peak, 300), (.peak, 1_000), (.peak, 3_000), (.highShelf, 8_000),
    ]

    public static func comfort(gains: [Double]) -> EqualizerCurve {
        EqualizerCurve(bands: zip(comfortBands, gains).map {
            EqualizerBand(kind: $0.0.kind, frequency: $0.0.frequency, gainDB: $0.1)
        })
    }
}

/// What the equalizer of one output was before a suggestion, to put it back in one gesture.
public struct EqualizerUndo: Equatable, Sendable {
    public let key: DeviceKey
    let curve: EqualizerCurve?
    let on: Bool?
}

extension SettingsStore {
    public func equalizerSuggestion(for key: DeviceKey) -> EqualizerSuggestion {
        EqualizerSuggestion(audiogram: output(key)?.latestAudiogram)
    }

    /// Applies the suggestion and switches the equalizer on, only because the user asked. Nil, and
    /// nothing changes, when there is no curve to suggest.
    public mutating func applyEqualizerSuggestion(_ key: DeviceKey) -> EqualizerUndo? {
        guard let before = output(key), case .curve(let curve) = equalizerSuggestion(for: key) else { return nil }
        setEqualizer(key, curve)
        setEqualizerOn(key, true)
        return EqualizerUndo(key: key, curve: before.equalizer, on: before.equalizerOn)
    }

    /// Flat and off rather than nil when nothing was set: an earlier version writes nil.
    public mutating func undo(_ undo: EqualizerUndo) {
        setEqualizer(undo.key, undo.curve ?? .comfort(gains: [0, 0, 0, 0, 0]))
        setEqualizerOn(undo.key, undo.on ?? false)
    }
}
