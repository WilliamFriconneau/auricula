// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class ThresholdCalibrationTests: XCTestCase {
    private let a = DeviceKey(rawValue: "bt:a")
    private let b = DeviceKey(rawValue: "bt:b")

    private func store() -> SettingsStore {
        var s = SettingsStore()
        for key in [a, b] {
            s.noteSeen(key: key, name: key.rawValue, kind: .bluetooth)
            s.setHeadphone(key, true)
        }
        return s
    }

    private func flat(_ gain: Double) -> [Int: Double] {
        Dictionary(uniqueKeysWithValues: ThresholdCalibration.frequencies.map { ($0, gain) })
    }

    /// Answers like ears whose threshold is `threshold`.
    private func search(threshold: Double) -> ThresholdCalibration.Search.State {
        var search = ThresholdCalibration.Search()
        for _ in 0..<60 {
            guard case .play(let gain) = search.state else { break }
            XCTAssertLessThanOrEqual(gain, ThresholdCalibration.maxGain)
            XCTAssertGreaterThanOrEqual(gain, ThresholdCalibration.minGain)
            search.answer(heard: gain >= threshold)
        }
        return search.state
    }

    func testSearchFindsTheThreshold() {
        XCTAssertEqual(search(threshold: -90), .found(gain: -90))
        XCTAssertEqual(search(threshold: -50), .found(gain: -50))
        XCTAssertEqual(search(threshold: -20), .notHeard)
        XCTAssertEqual(search(threshold: -200), .tooQuietToFind)
    }

    func testFirstHeadphoneIsTheReferenceAt100() {
        var s = store()
        XCTAssertEqual(s.recordThresholds(a, flat(-90)), .reference)
        XCTAssertEqual(s.calibrationReference, a)
        XCTAssertNil(s.output(a)?.calibratedMaxDB)
    }

    func testLouderHeadphoneIsAppliedAtOnce() {
        var s = store()
        _ = s.recordThresholds(a, flat(-90))
        // Heard with 10 dB less gain: 10 dB louder than the reference.
        XCTAssertEqual(s.recordThresholds(b, flat(-100)), .applied(110))
        XCTAssertEqual(s.output(b)?.calibratedMaxDB, 110)
    }

    func testQuieterHeadphoneNeedsConfirmation() {
        var s = store()
        _ = s.recordThresholds(a, flat(-90))
        XCTAssertEqual(s.recordThresholds(b, flat(-80)), .needsConfirmation(90))
        XCTAssertNil(s.output(b)?.calibratedMaxDB)
    }

    func testUnusableRunsChangeNothing() {
        var s = store()
        _ = s.recordThresholds(a, flat(-90))
        XCTAssertEqual(s.recordThresholds(b, [1000: -90]), .unusable)
        XCTAssertNil(s.output(b)?.calibratedMaxDB)
        XCTAssertNil(s.output(b)?.audiograms, "incomplete runs are not kept")
        XCTAssertEqual(s.recordThresholds(b, flat(-130)), .unusable, "above the range")
        XCTAssertNil(s.output(b)?.calibratedMaxDB)
    }

    func testRunsAreDatedAndTheFormerOnesKept() {
        var s = store()
        _ = s.recordThresholds(a, flat(-90), now: Date(timeIntervalSince1970: 1))
        _ = s.recordThresholds(a, flat(-85), now: Date(timeIntervalSince1970: 2))
        XCTAssertEqual(s.output(a)?.audiograms?.count, 2)
        XCTAssertEqual(s.output(a)?.latestAudiogram?.gains, flat(-85))
    }

    func testOnlyTheMiddleFrequenciesCompare() {
        XCTAssertEqual(ThresholdCalibration.frequencies.first, 1000)
        XCTAssertEqual(Set(ThresholdCalibration.frequencies), [250, 500, 1000, 2000, 4000, 8000])
        var s = store()
        _ = s.recordThresholds(a, flat(-90))
        var other = flat(-100)
        other[250] = -60
        other[8000] = nil
        XCTAssertEqual(s.recordThresholds(b, other), .applied(110))
    }

    func testDisagreeingRunIsKeptButChangesNoLimit() {
        var s = store()
        _ = s.recordThresholds(a, flat(-90))
        var other = flat(-90)
        other[2000] = -60
        XCTAssertEqual(s.recordThresholds(b, other), .unusable)
        XCTAssertNil(s.output(b)?.calibratedMaxDB)
        XCTAssertEqual(s.output(b)?.audiograms?.count, 1)
    }

    func testChangesAreDatedAndRemovalsRemembered() {
        var s = store()
        let before = s
        let now = Date(timeIntervalSince1970: 10)
        s.setTarget(a, 70)
        s.stamp(since: before, now: now)
        XCTAssertEqual(s.output(a)?.modifiedAt, now)
        XCTAssertNil(s.output(b)?.modifiedAt)
        XCTAssertNil(s.globalModifiedAt)

        var seen = s
        seen.noteSeen(key: a, name: a.rawValue, kind: .bluetooth, now: Date(timeIntervalSince1970: 20))
        seen.stamp(since: s, now: Date(timeIntervalSince1970: 20))
        XCTAssertEqual(seen.output(a)?.modifiedAt, now, "being seen is not a change")

        let kept = s
        s.forget(b)
        s.stamp(since: kept, now: now)
        XCTAssertEqual(s.removedOutputs, [b: now])
    }

    func testForgettingTheReferenceAndRoundTrip() throws {
        var s = store()
        _ = s.recordThresholds(a, flat(-90))
        let read = try JSONDecoder().decode(SettingsStore.self, from: try JSONEncoder().encode(s))
        XCTAssertEqual(read.calibrationReference, a)
        XCTAssertEqual(read.output(a)?.latestAudiogram?.gains, flat(-90))
        s.forget(a)
        XCTAssertNil(s.calibrationReference)
        XCTAssertEqual(s.recordThresholds(b, flat(-90)), .reference)
    }

    // MARK: The proposal made at the first connection

    func testTestIsProposedForAnUntestedHeadphone() {
        var s = store()
        XCTAssertTrue(s.proposesThresholdTest(a))
        s.declineThresholdTest(a)
        XCTAssertFalse(s.proposesThresholdTest(a), "turned down once: no proposal again")
        XCTAssertTrue(s.proposesThresholdTest(b), "each headphone has its own proposal")
    }

    func testTheProposalGoesAwayOnceTheHeadphoneIsTested() {
        var s = store()
        _ = s.recordThresholds(a, flat(-90))
        XCTAssertFalse(s.proposesThresholdTest(a))
        XCTAssertTrue(s.proposesThresholdTest(b))
    }

    func testOnlyAHeadphoneTheUserConfirmedIsProposed() {
        var s = SettingsStore()
        let speakers = DeviceKey(rawValue: "uid:speakers")
        s.noteSeen(key: speakers, name: "MacBook Pro Speakers", kind: .builtIn)
        XCTAssertFalse(s.proposesThresholdTest(speakers), "learned speakers are never asked about")
        XCTAssertFalse(s.proposesThresholdTest(b), "an output nobody has seen is not proposed")
    }

    func testATurnedDownProposalSurvivesARelaunch() throws {
        var s = store()
        s.declineThresholdTest(b)
        let back = SettingsStore.decoded(from: try s.encoded())
        XCTAssertFalse(back.proposesThresholdTest(b))
        XCTAssertTrue(back.proposesThresholdTest(a))
    }
}
