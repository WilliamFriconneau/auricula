// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Waiting for silence before a test tone: the quick level test never plays over someone
/// else's music, and never takes the blame for it either.
public struct TestToneGate: Sendable {
    /// Quiet needed before a tone starts. Our choice, not a sourced value.
    public static let quietPeriod: TimeInterval = 2
    private var silentSince: Date?

    public init() {}

    /// `true` while another sound plays: the test waits, and the count starts again each time
    /// a sound comes back. `false` opens it after the quiet period.
    ///
    /// `nil` means macOS did not say who plays: the tone goes ahead. A beep of our own harms
    /// nothing, and refusing on an unknown answer would make the test impossible on an output
    /// whose level estimate never runs. This is the opposite of `UpdateInstallGate`, where an
    /// unknown answer counts as busy because installing during a call is destructive.
    public mutating func mayPlay(otherSoundPlaying: Bool?, now: Date) -> Bool {
        switch otherSoundPlaying {
        case .some(true):
            silentSince = nil
            return false
        case .some(false):
            let since = silentSince ?? now
            silentSince = since
            return now.timeIntervalSince(since) >= Self.quietPeriod
        case .none:
            silentSince = nil
            return true
        }
    }
}

extension ThresholdCalibration {
    /// A frequency as it is written on screen: the caller gives the thousands separator of its
    /// language, a no-break space in French ("1 000") and a comma in English ("1,000"), and "250"
    /// stays plain. A thin space (U+202F) was tried first: at the interface's text size it reads
    /// as no space at all, which the capture showed.
    public static func frequencyLabel(_ hertz: Int, thousandsSeparator: String) -> String {
        guard hertz >= 1000 else { return String(hertz) }
        let thousands = hertz / 1000
        let rest = hertz % 1000
        return "\(thousands)\(thousandsSeparator)\(String(format: "%03d", rest))"
    }
}
