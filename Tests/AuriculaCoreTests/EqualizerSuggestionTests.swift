// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class EqualizerSuggestionTests: XCTestCase {
    private let key = DeviceKey(rawValue: "test:headphone")

    /// A run that follows the typical threshold shape, shifted by `offsets` at some frequencies.
    private func run(_ offsets: [Int: Double] = [:], level: Double = -80) -> [Int: Double] {
        Dictionary(uniqueKeysWithValues: EqualizerSuggestion.typicalThresholdDB.map {
            ($0.key, level + $0.value + (offsets[$0.key] ?? 0))
        })
    }

    private func gains(_ gains: [Int: Double]) -> [Double]? {
        guard case .curve(let curve) = EqualizerSuggestion(audiogram: Audiogram(date: Date(), gains: gains))
        else { return nil }
        return curve.bands.map(\.gainDB)
    }

    private func store(_ audiogram: [Int: Double]?) -> SettingsStore {
        var output = KnownOutput(key: key, name: "Headphone", kind: .bluetooth, isHeadphone: true)
        output.audiograms = audiogram.map { [Audiogram(date: Date(), gains: $0)] }
        var store = SettingsStore()
        store.outputs = [output]
        return store
    }

    func testNoTestOrIncompleteTestSuggestsNothingAndChangesNothing() {
        XCTAssertEqual(EqualizerSuggestion(audiogram: nil), .noTest)
        var partial = run([8000: 20])
        partial[250] = nil
        XCTAssertEqual(EqualizerSuggestion(audiogram: Audiogram(date: Date(), gains: partial)), .incompleteTest)
        for audiogram in [nil, partial] {
            var s = store(audiogram)
            let before = s.output(key)
            XCTAssertNil(s.applyEqualizerSuggestion(key))
            XCTAssertEqual(s.output(key), before)
        }
    }

    func testTypicalShapeSuggestsNoChangeAtAnyLevel() {
        for level in [-100.0, -60] {
            XCTAssertEqual(EqualizerSuggestion(audiogram: Audiogram(date: Date(), gains: run(level: level))),
                           .noChange)
        }
    }

    func testGapsAreCappedBothWays() {
        XCTAssertEqual(gains(run([250: 40, 500: 0, 8000: 30])), [0, 6, 0, 0, 6])
        XCTAssertEqual(gains(run([8000: -30])), [0, 0, 0, 0, -6])
        XCTAssertEqual(gains(run([2000: 3, 4000: 9])), [0, -1, -1, 5, -1])
    }

    func testSuggestionIsNeverAppliedAloneAndIsUndone() throws {
        var s = store(run([8000: 30]))
        _ = s.equalizerSuggestion(for: key)
        XCTAssertNil(s.output(key)?.equalizer)
        XCTAssertNil(s.activeEqualizer(for: key))

        let undo = try XCTUnwrap(s.applyEqualizerSuggestion(key))
        XCTAssertEqual(s.activeEqualizer(for: key)?.bands.map(\.gainDB), [0, 0, 0, 0, 6])
        s.undo(undo)
        XCTAssertNil(s.activeEqualizer(for: key))
        XCTAssertEqual(s.output(key)?.equalizer?.isFlat, true)

        let own = EqualizerCurve.comfort(gains: [2, 0, 0, 0, -3])
        s.setEqualizer(key, own)
        s.setEqualizerOn(key, true)
        let second = try XCTUnwrap(s.applyEqualizerSuggestion(key))
        s.undo(second)
        XCTAssertEqual(s.activeEqualizer(for: key)?.bands.map(\.gainDB), [2, 0, 0, 0, -3])
    }
}
