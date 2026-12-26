// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class EqualizerSettingsTests: XCTestCase {
    private let key = DeviceKey(rawValue: "headphone")
    private let boost = EqualizerCurve(bands: [EqualizerBand(kind: .lowShelf, frequency: 120, gainDB: 6),
                                               EqualizerBand(frequency: 3_000, gainDB: -4, q: 2)])

    private func store(headphone: Bool = true) -> SettingsStore {
        var s = SettingsStore()
        s.noteSeen(key: key, name: "Headphone", kind: .bluetooth, now: Date(timeIntervalSince1970: 1_000))
        if headphone { s.setHeadphone(key, true) }
        return s
    }

    func testOffByDefaultAndRecordingACurveDoesNotSwitchItOn() {
        var s = store()
        XCTAssertNil(s.output(key)?.equalizer)
        XCTAssertNil(s.activeEqualizer(for: key))
        s.setEqualizer(key, boost)
        XCTAssertNil(s.activeEqualizer(for: key))
        s.setEqualizerOn(key, true)
        XCTAssertEqual(s.activeEqualizer(for: key), boost)
        XCTAssertNil(s.activeEqualizer(for: DeviceKey(rawValue: "unknown")))
        XCTAssertNil(s.activeEqualizer(for: nil))
    }

    func testGainTextUsesRealMinusAndNoPlusOnZero() {
        XCTAssertEqual(EqualizerGainText.gain(0), "0 dB")
        XCTAssertEqual(EqualizerGainText.gain(-0.4), "0 dB")
        XCTAssertEqual(EqualizerGainText.gain(4), "+4 dB")
        XCTAssertEqual(EqualizerGainText.gain(-2), "\u{2212}2 dB")
        XCTAssertEqual(EqualizerGainText.gain(-12), "\u{2212}12 dB")
        XCTAssertEqual(EqualizerGainText.gain(12), "+12 dB")
        XCTAssertEqual(EqualizerGainText.axisTick(0), "0")
        XCTAssertEqual(EqualizerGainText.axisTick(-10), "\u{2212}10")
        XCTAssertEqual(EqualizerGainText.axisTick(-5), "\u{2212}5")
        XCTAssertEqual(EqualizerGainText.axisTick(5), "5")
        XCTAssertEqual(EqualizerGainText.axisTick(10), "10")
    }

    func testFlatCurveMeansUnchangedSound() {
        var s = store()
        s.setEqualizerOn(key, true)
        XCTAssertNil(s.activeEqualizer(for: key))
        s.setEqualizer(key, EqualizerCurve(bands: [EqualizerBand(frequency: 1_000)]))
        XCTAssertNil(s.activeEqualizer(for: key))
    }

    func testSettingsWrittenBeforeTheEqualizerAreReadWithoutLoss() throws {
        var old = store()
        old.setTarget(key, 75)
        old.setCalibration(key, 105)
        let data = try old.encoded()
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("equalizer"))
        let read = SettingsStore.decoded(from: data)
        XCTAssertEqual(read.outputs, old.outputs)
        XCTAssertNil(read.activeEqualizer(for: key))
    }

    func testCurveSurvivesSavingEvenWithAbsurdValues() throws {
        var s = store()
        s.setEqualizer(key, EqualizerCurve(bands: [EqualizerBand(frequency: .nan, gainDB: .infinity, q: -.infinity)]))
        s.setEqualizerOn(key, true)
        let read = SettingsStore.decoded(from: try s.encoded())
        XCTAssertEqual(read.output(key)?.equalizer,
                       EqualizerCurve(bands: [EqualizerBand(frequency: 1_000, gainDB: 12, q: 0.3)]))
        XCTAssertEqual(read.output(key)?.equalizerOn, true)
    }

    func testBoostsDoNotPassAVolumeLimit() {
        var s = store()
        s.setEqualizer(key, boost)
        s.setEqualizerOn(key, true)
        s.global.useVolumeCap = true
        XCTAssertEqual(s.activeEqualizer(for: key)?.bands.map(\.gainDB), [0, -4])

        var speaker = store(headphone: false)
        speaker.setEqualizer(key, boost)
        speaker.setEqualizerOn(key, true)
        XCTAssertEqual(speaker.activeEqualizer(for: key), boost)
        speaker.setSpeakerLimit(key, true)
        XCTAssertEqual(speaker.activeEqualizer(for: key)?.bands.map(\.gainDB), [0, -4])
    }

    func testCurveFollowsToAnotherMacAndAnEarlierVersionDoesNotEraseIt() {
        let before = store()
        var mine = before
        mine.setEqualizer(key, boost)
        mine.setEqualizerOn(key, true)
        mine.stamp(since: before, now: Date(timeIntervalSince1970: 2_000))
        XCTAssertEqual(mine.output(key)?.modifiedAt, Date(timeIntervalSince1970: 2_000))

        let other = before.merging(SyncDocument(mine, includeAudiograms: false), includeAudiograms: false)
        XCTAssertEqual(other.store.activeEqualizer(for: key), boost)
        XCTAssertTrue(other.pending.isEmpty)

        // An earlier version writes the same output, later, without any equalizer field.
        var earlier = before
        earlier.outputs[0].modifiedAt = Date(timeIntervalSince1970: 3_000)
        let merged = mine.merging(SyncDocument(earlier, includeAudiograms: false), includeAudiograms: false)
        XCTAssertEqual(merged.store.activeEqualizer(for: key), boost)
    }
}
