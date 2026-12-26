// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Relative calibration from the quietest tone the same person hears on each headphone.
///
/// A "gain" is the total digital attenuation of a test tone (device volume in dB below maximum
/// plus signal level in dBFS), so it is always negative. The same ears need the same sound
/// pressure to hear the same tone: a headphone that needs less gain than the reference is louder.
/// This is a relative ESTIMATE, not a hearing test and not a measurement.
public enum ThresholdCalibration {
    /// In test order: 1000 Hz first, the easiest tone to recognise.
    public static let frequencies = [1000, 250, 500, 2000, 4000, 8000]
    /// The only ones that compare two headphones, and the only ones a run must have. Headphones
    /// and their fit differ too much at the other frequencies, which are only kept.
    public static let comparisonFrequencies = [500, 1000, 2000]
    /// Loudest estimated level a test tone may reach, assuming the most sensitive headphone.
    public static let toneCapDB = 80.0
    public static let maxGain = toneCapDB - AudioSettings.calibrationRange.upperBound
    public static let minGain = -130.0
    /// Wider disagreement between frequencies than this means the run is not usable.
    public static let maxSpreadDB = 10.0

    /// Staircase for one tone: 10 dB down when heard, 5 dB up when not. The threshold is the
    /// first level heard twice while going up.
    public struct Search: Equatable, Sendable {
        public enum State: Equatable, Sendable {
            case play(gain: Double)
            case found(gain: Double)
            /// Not heard even at the cap.
            case notHeard
            /// Still heard at the quietest level: the true threshold is lower.
            case tooQuietToFind
        }

        public private(set) var state = State.play(gain: maxGain - 10)
        private var ascending = false
        private var hits: [Double: Int] = [:]

        public init() {}

        public mutating func answer(heard: Bool) {
            guard case .play(let gain) = state else { return }
            if heard {
                if ascending {
                    hits[gain, default: 0] += 1
                    if hits[gain] == 2 { state = .found(gain: gain); return }
                }
                if gain <= minGain { state = .tooQuietToFind; return }
                ascending = false
                state = .play(gain: max(minGain, gain - 10))
            } else {
                if gain >= maxGain { state = .notHeard; return }
                ascending = true
                state = .play(gain: min(maxGain, gain + 5))
            }
        }
    }

    /// Level of the new headphone at full volume, from thresholds (frequency to gain) measured
    /// on it and on the reference. Nil when the two runs do not give a usable answer.
    public static func calibratedMaxDB(reference: [Int: Double], referenceMaxDB: Double,
                                       new: [Int: Double]) -> Double? {
        let offsets = comparisonFrequencies.compactMap { f -> Double? in
            guard let r = reference[f], let n = new[f] else { return nil }
            return r - n
        }.sorted()
        guard offsets.count == comparisonFrequencies.count, offsets[offsets.count - 1] - offsets[0] <= maxSpreadDB
        else { return nil }
        let value = referenceMaxDB + offsets[offsets.count / 2]
        // Above the range, cutting the value down would protect less than measured.
        guard value <= AudioSettings.calibrationRange.upperBound else { return nil }
        return max(AudioSettings.calibrationRange.lowerBound, value.rounded())
    }
}

public enum CalibrationOutcome: Equatable, Sendable {
    /// This output is now the reference; its value does not change.
    case reference
    /// Applied: the limit is as strict as before or stricter.
    case applied(Double)
    /// Would protect less than today: nothing changes until the user confirms with `setCalibration`.
    case needsConfirmation(Double)
    case unusable
}

extension SettingsStore {
    /// Records a threshold run for one headphone, dated, next to the former ones. The first
    /// headphone becomes the reference.
    public mutating func recordThresholds(_ key: DeviceKey, _ gains: [Int: Double],
                                          now: Date = Date()) -> CalibrationOutcome {
        guard let target = output(key), target.isHeadphone && target.canBeHeadphone,
              ThresholdCalibration.comparisonFrequencies.allSatisfy({ gains[$0] != nil })
        else { return .unusable }

        let reference = calibrationReference.flatMap { output($0) }
        addAudiogram(key, Audiogram(date: now, gains: gains))
        guard let reference, reference.key != key, let referenceGains = reference.latestAudiogram?.gains else {
            calibrationReference = key
            return .reference
        }
        let current = target.calibratedMaxDB ?? AudioSettings.defaultCalibration
        guard let value = ThresholdCalibration.calibratedMaxDB(
            reference: referenceGains,
            referenceMaxDB: reference.calibratedMaxDB ?? AudioSettings.defaultCalibration,
            new: gains)
        else { return .unusable }
        if value < current { return .needsConfirmation(value) }
        setCalibration(key, value)
        return .applied(value)
    }

    private mutating func addAudiogram(_ key: DeviceKey, _ audiogram: Audiogram) {
        guard let i = outputs.firstIndex(where: { $0.key == key }) else { return }
        outputs[i].audiograms = (outputs[i].audiograms ?? []) + [audiogram]
    }
}
