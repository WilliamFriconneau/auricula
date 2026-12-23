// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

// Addresses below are from the documentation range of RFC 7042 (00-00-5E-00-53-xx), not real devices.
final class SettingsTests: XCTestCase {
    func testBluetoothKeyNormalisation() {
        let out = DeviceKey(coreAudioUID: "00-00-5E-00-53-01:output")
        let inp = DeviceKey(coreAudioUID: "00-00-5e-00-53-01:input")
        XCTAssertEqual(out, inp)
        XCTAssertEqual(out.rawValue, "bt:00:00:5e:00:53:01")
        XCTAssertEqual(DeviceKey(coreAudioUID: "BuiltInSpeakerDevice").rawValue, "uid:BuiltInSpeakerDevice")
        XCTAssertNil(DeviceKey.bluetoothAddress(in: "AppleUSBAudioEngine:Vendor:Product:1"))
    }

    private let buds = DeviceKey(coreAudioUID: "00-00-5E-00-53-01:output")
    private let other = DeviceKey(coreAudioUID: "00-00-5E-00-53-02:output")
    private let speakers = DeviceKey(coreAudioUID: "BuiltInSpeakerDevice")

    func testNewBluetoothOutputIsNotLimited() {
        var store = SettingsStore()
        store.noteSeen(key: buds, name: "Placeholder Buds", kind: .bluetooth)
        XCTAssertEqual(store.outputs.count, 1)
        XCTAssertFalse(store.output(buds)!.isHeadphone)
        XCTAssertNil(store.plan(for: buds))
        XCTAssertTrue(store.needsQuestion(buds))
        store.decline(buds)
        XCTAssertFalse(store.needsQuestion(buds))
        XCTAssertNil(store.plan(for: buds))
        XCTAssertNil(store.plan(for: nil))
    }

    func testSpeakersAreNeverLimitedEvenIfTickedByMistake() {
        var store = SettingsStore()
        store.noteSeen(key: speakers, name: "MacBook Pro Speakers", kind: .builtIn)
        XCTAssertFalse(store.needsQuestion(speakers))
        store.setHeadphone(speakers, true)
        XCTAssertFalse(store.output(speakers)!.isHeadphone)
        // Even a stored entry forced to "headphone" does not act.
        store.outputs[0].isHeadphone = true
        store.outputs[0].limiterEnabled = true
        XCTAssertFalse(store.outputs[0].isLimited)
        XCTAssertNil(store.plan(for: speakers))
        // Display and virtual outputs too.
        for kind in [OutputTransport.display, .virtual, .aggregate] {
            let k = DeviceKey(rawValue: "uid:x-\(kind)")
            store.noteSeen(key: k, name: "Other", kind: kind)
            store.setHeadphone(k, true)
            XCTAssertNil(store.plan(for: k))
        }
    }

    func testTickedOutputHasItsOwnLimit() {
        var store = SettingsStore()
        store.noteSeen(key: buds, name: "Placeholder Buds", kind: .bluetooth)
        store.noteSeen(key: other, name: "Other Buds", kind: .bluetoothLE)
        store.setHeadphone(buds, true)
        XCTAssertEqual(store.plan(for: buds)?.targetDB, 80)
        store.setTarget(buds, 72)
        XCTAssertEqual(store.plan(for: buds)?.targetDB, 72)
        XCTAssertNil(store.plan(for: other))
        store.setHeadphone(other, true)
        store.setTarget(other, 90)
        XCTAssertEqual(store.plan(for: buds)?.targetDB, 72)
        XCTAssertEqual(store.plan(for: other)?.targetDB, 90)
        store.setLimiter(buds, false)
        XCTAssertNil(store.plan(for: buds))
        store.setLimiter(buds, true)
        store.setHeadphone(buds, false)
        XCTAssertNil(store.plan(for: buds))
        // The limit is clamped to the allowed range.
        store.setTarget(other, 500)
        XCTAssertEqual(store.output(other)!.targetDB, AudioSettings.targetRange.upperBound)
        // A seen-again output keeps its choices and gets a fresh name.
        store.noteSeen(key: other, name: "Renamed Buds", kind: .bluetoothLE)
        XCTAssertEqual(store.output(other)!.name, "Renamed Buds")
        XCTAssertTrue(store.output(other)!.isHeadphone)
        store.forget(other)
        XCTAssertNil(store.output(other))
    }

    // MARK: First-connection question, speakers, forgetting an output

    func testQuestionYesTicksTheOutputAndStartsLimiting() {
        var store = SettingsStore()
        store.noteSeen(key: buds, name: "Placeholder Buds", kind: .bluetooth)
        guard case .question(let o) = store.state(for: buds) else { return XCTFail("expected the question") }
        XCTAssertEqual(o.key, buds)
        XCTAssertNil(store.plan(for: buds))
        store.answer(buds, isHeadphone: true)
        guard case .limited(let after) = store.state(for: buds) else { return XCTFail("expected limited") }
        XCTAssertTrue(after.isHeadphone)
        XCTAssertEqual(store.plan(for: buds)?.targetDB, store.global.defaultTargetDB)
        XCTAssertFalse(store.needsQuestion(buds))
    }

    func testQuestionNoKeepsTheOutputUnlimitedAndIsNotAskedAgain() {
        var store = SettingsStore()
        store.noteSeen(key: buds, name: "Placeholder Buds", kind: .bluetooth)
        store.answer(buds, isHeadphone: false)
        XCTAssertEqual(store.state(for: buds), .noLimit)
        XCTAssertNil(store.plan(for: buds))
        XCTAssertFalse(store.output(buds)!.isHeadphone)
        // Seeing the output again does not bring the question back.
        store.noteSeen(key: buds, name: "Placeholder Buds", kind: .bluetooth)
        XCTAssertEqual(store.state(for: buds), .noLimit)
        // Unticking a headphone counts as an answer as well.
        store.answer(buds, isHeadphone: true)
        store.setHeadphone(buds, false)
        XCTAssertEqual(store.state(for: buds), .noLimit)
        // Answering for an unknown output changes nothing.
        store.answer(other, isHeadphone: false)
        XCTAssertTrue(store.declined.contains(buds) && !store.declined.contains(other))
    }

    func testSpeakersGetNoQuestionAndCannotBeTicked() {
        var store = SettingsStore()
        store.noteSeen(key: speakers, name: "MacBook Pro Speakers", kind: .builtIn)
        XCTAssertFalse(store.output(speakers)!.canBeHeadphone)
        XCTAssertEqual(store.state(for: speakers), .noLimit)
        store.answer(speakers, isHeadphone: true)
        XCTAssertEqual(store.state(for: speakers), .noLimit)
        XCTAssertFalse(store.output(speakers)!.isHeadphone)
        XCTAssertNil(store.plan(for: speakers))
        XCTAssertEqual(store.state(for: nil), .noOutput)
        XCTAssertEqual(store.state(for: other), .noLimit)
    }

    func testForgettingAnOutput() {
        var store = SettingsStore()
        store.noteSeen(key: buds, name: "Placeholder Buds", kind: .bluetooth)
        store.noteSeen(key: other, name: "Other Buds", kind: .bluetooth)
        store.noteSeen(key: speakers, name: "MacBook Pro Speakers", kind: .builtIn)
        store.setHeadphone(buds, true)
        // Not the current output, not the speakers.
        XCTAssertFalse(store.canForget(buds, current: buds))
        XCTAssertTrue(store.canForget(buds, current: other))
        XCTAssertFalse(store.canForget(speakers, current: other))
        XCTAssertFalse(store.canForget(DeviceKey(rawValue: "uid:unknown"), current: nil))
        store.decline(other)
        store.forget(other)
        XCTAssertNil(store.output(other))
        XCTAssertFalse(store.declined.contains(other))
        XCTAssertEqual(store.outputs.count, 2)
        // Seen again, it comes back as a new output: not limited, question asked.
        store.noteSeen(key: other, name: "Other Buds", kind: .bluetooth)
        XCTAssertEqual(store.state(for: other), .question(store.output(other)!))
        XCTAssertNil(store.plan(for: other))
    }

    func testRoundTrip() throws {
        var store = SettingsStore()
        store.noteSeen(key: buds, name: "Placeholder Buds", kind: .bluetooth, now: Date(timeIntervalSince1970: 1_000))
        store.setHeadphone(buds, true)
        store.decline(other)
        store.global.defaultTargetDB = 80
        let back = SettingsStore.decoded(from: try store.encoded())
        XCTAssertEqual(back, store)
        XCTAssertEqual(SettingsStore.decoded(from: Data("garbage".utf8)), SettingsStore())
    }

    func testMigrationFromGlobalAndOverrides() throws {
        var old = LegacySettingsStore()
        old.global.limiterEnabled = true
        old.global.targetDB = 88
        old.global.calibratedMaxDB = 105
        old.global.useVolumeCap = true
        old.global.blockHeadsetMic = false
        var o = LegacyOverride()
        o.targetDB = 75
        old.overrides[buds] = o
        var o2 = LegacyOverride()
        o2.limiterEnabled = false
        old.overrides[other] = o2
        old.names[buds] = "Placeholder Buds"
        let data = try JSONEncoder().encode(old)
        let now = Date(timeIntervalSince1970: 5_000)
        let s = SettingsStore.decoded(from: data, now: now)
        XCTAssertEqual(s.schema, SettingsStore.currentSchema)
        XCTAssertFalse(s.global.blockHeadsetMic)
        XCTAssertEqual(s.global.calibratedMaxDB, 105)
        XCTAssertTrue(s.global.useVolumeCap)
        XCTAssertEqual(s.global.defaultTargetDB, 88)
        // Per-device entries existed: no wireless headphone is adopted later.
        XCTAssertNil(s.legacyHeadphone)
        XCTAssertEqual(s.outputs.count, 2)
        let a = try XCTUnwrap(s.output(buds))
        XCTAssertTrue(a.isHeadphone)
        XCTAssertTrue(a.limiterEnabled)
        XCTAssertEqual(a.targetDB, 75)
        XCTAssertEqual(a.name, "Placeholder Buds")
        XCTAssertEqual(a.lastSeen, now)
        XCTAssertEqual(a.kind, .bluetooth)
        let b = try XCTUnwrap(s.output(other))
        XCTAssertTrue(b.isHeadphone)
        XCTAssertFalse(b.limiterEnabled)
        XCTAssertEqual(b.targetDB, 88)
        // A device with no override is not in the list.
        XCTAssertNil(s.output(speakers))
        // The migrated store is stable once saved.
        XCTAssertEqual(SettingsStore.decoded(from: try s.encoded()), s)
        // Empty legacy preferences give defaults, plus the pending wireless headphone adoption.
        var empty = SettingsStore.decoded(from: try JSONEncoder().encode(LegacySettingsStore()))
        XCTAssertEqual(empty.legacyHeadphone, LegacyHeadphoneAdoption(limiterEnabled: false, targetDB: 85))
        empty.legacyHeadphone = nil
        // The limit of the earlier version is a stored value: it is kept.
        var expected = SettingsStore()
        expected.global.defaultTargetDB = 85
        XCTAssertEqual(empty, expected)
    }

    /// Fictitious preferences in the exact shape written by 0.1.1 (global settings only, empty
    /// override and name lists), then the outputs as they appear after the update.
    func testMigrationOfGlobalOnlyPreferencesAdoptsTheFirstWirelessHeadphone() throws {
        let stored = #"{"global":{"blockHeadsetMic":true,"calibratedMaxDB":102,"limiterEnabled":true,"targetDB":82,"useVolumeCap":true},"names":[],"overrides":[]}"#
        var s = SettingsStore.decoded(from: Data(stored.utf8), now: Date(timeIntervalSince1970: 1_000))
        XCTAssertEqual(s.schema, SettingsStore.currentSchema)
        XCTAssertTrue(s.global.blockHeadsetMic)
        XCTAssertEqual(s.global.calibratedMaxDB, 102)
        XCTAssertTrue(s.global.useVolumeCap)
        XCTAssertEqual(s.global.defaultTargetDB, 82)
        XCTAssertTrue(s.outputs.isEmpty)
        XCTAssertNotNil(s.legacyHeadphone)

        // Saved, then read again at the next launch: the pending adoption survives.
        s = SettingsStore.decoded(from: try s.encoded())
        XCTAssertNotNil(s.legacyHeadphone)

        // Speakers and a virtual device come first: never marked, and they do not use the adoption.
        let virtualKey = DeviceKey(coreAudioUID: "PlaceholderVirtualDevice")
        s.noteSeen(key: speakers, name: "Placeholder Speakers", kind: .builtIn)
        s.noteSeen(key: virtualKey, name: "Placeholder Virtual", kind: .virtual)
        XCTAssertFalse(s.output(speakers)!.isHeadphone)
        XCTAssertFalse(s.output(virtualKey)!.isHeadphone)
        XCTAssertNil(s.plan(for: speakers))
        XCTAssertNotNil(s.legacyHeadphone)

        // The earbuds: marked as a headphone with the 0.1.1 limiter values.
        s.noteSeen(key: buds, name: "Placeholder Buds", kind: .bluetooth)
        let a = try XCTUnwrap(s.output(buds))
        XCTAssertTrue(a.isHeadphone)
        XCTAssertTrue(a.limiterEnabled)
        XCTAssertEqual(a.targetDB, 82)
        XCTAssertEqual(s.plan(for: buds), LimiterPlan(targetDB: 82, calibratedMaxDB: 102, useVolumeCap: true))
        XCTAssertNil(s.legacyHeadphone)

        // Any later wireless output starts unmarked and gets the question.
        s.noteSeen(key: other, name: "Placeholder Speaker", kind: .bluetooth)
        XCTAssertFalse(s.output(other)!.isHeadphone)
        XCTAssertTrue(s.needsQuestion(other))
        XCTAssertNil(s.plan(for: other))
        XCTAssertEqual(SettingsStore.decoded(from: try s.encoded()), s)
    }

    func testMigrationKeepsAnOffLimiterOff() {
        let stored = #"{"global":{"blockHeadsetMic":false,"calibratedMaxDB":100,"limiterEnabled":false,"targetDB":85,"useVolumeCap":false},"names":[],"overrides":[]}"#
        var s = SettingsStore.decoded(from: Data(stored.utf8))
        XCTAssertFalse(s.global.blockHeadsetMic)
        s.noteSeen(key: buds, name: "Placeholder Buds", kind: .bluetooth)
        XCTAssertTrue(s.output(buds)!.isHeadphone)
        XCTAssertFalse(s.output(buds)!.limiterEnabled)
        XCTAssertNil(s.plan(for: buds))
    }
}

final class LevelMathTests: XCTestCase {
    func testConversions() {
        XCTAssertEqual(LevelMath.linear(fromDB: -6.0206), 0.5, accuracy: 1e-4)
        XCTAssertEqual(LevelMath.db(fromLinear: 0.1), -20, accuracy: 1e-9)
        XCTAssertEqual(LevelMath.db(fromLinear: 0), LevelMath.floorDB)
        XCTAssertEqual(LevelMath.estimatedVolumeDB(fromScalar: 0.5), -12.04, accuracy: 0.01)
        XCTAssertEqual(LevelMath.estimatedScalar(fromVolumeDB: LevelMath.estimatedVolumeDB(fromScalar: 0.3)), 0.3, accuracy: 1e-9)
    }

    func testEstimatedSPLAndCeiling() {
        XCTAssertEqual(LevelMath.estimatedSPL(calibratedMaxDB: 100, volumeDB: -10, signalDBFS: -6), 84)
        // 85 dB target, 100 dB calibration, full volume: ceiling -15 dBFS.
        XCTAssertEqual(LevelMath.limiterCeilingDBFS(targetDB: 85, calibratedMaxDB: 100, volumeDB: 0), -15)
        // Volume already 20 dB down: no limiting needed.
        XCTAssertEqual(LevelMath.limiterCeilingDBFS(targetDB: 85, calibratedMaxDB: 100, volumeDB: -20), 0)
        XCTAssertEqual(LevelMath.limiterCeilingDBFS(targetDB: 20, calibratedMaxDB: 120, volumeDB: 0), -60)
        XCTAssertEqual(LevelMath.volumeCapDB(targetDB: 85, calibratedMaxDB: 100), -15)
        XCTAssertEqual(LevelMath.volumeCapDB(targetDB: 105, calibratedMaxDB: 100), 0)
    }
}

final class PeakLimiterTests: XCTestCase {
    func testTransparentBelowCeiling() {
        var l = PeakLimiter()
        l.setCeiling(dbfs: -6)
        var buf: [Float] = (0..<512).map { Float(sin(Double($0) * 0.1) * 0.3) }
        let orig = buf
        l.process(interleaved: &buf, channels: 2)
        XCTAssertEqual(buf, orig)
        XCTAssertEqual(l.lastMinGain, 1)
    }

    func testNeverExceedsCeiling() {
        var l = PeakLimiter()
        l.setCeiling(dbfs: -15)
        let ceil = Float(LevelMath.linear(fromDB: -15))
        var buf: [Float] = (0..<4800).map { i in Float(sin(Double(i) * 0.05)) * (i % 7 == 0 ? 1.4 : 0.9) }
        l.process(interleaved: &buf, channels: 2)
        XCTAssertLessThanOrEqual(buf.map(abs).max()!, ceil + 1e-6)
        XCTAssertLessThan(l.lastMinGain, 1)
    }

    func testReleaseRecovers() {
        var l = PeakLimiter(sampleRate: 48_000, releaseSeconds: 0.01)
        l.setCeiling(dbfs: -6)
        var loud: [Float] = [Float](repeating: 1, count: 200)
        l.process(interleaved: &loud, channels: 1)
        var quiet: [Float] = [Float](repeating: 0.1, count: 48_00)
        l.process(interleaved: &quiet, channels: 1)
        XCTAssertEqual(quiet.last!, 0.1, accuracy: 1e-3)
    }
}

final class MicPolicyTests: XCTestCase {
    let bt = InputDeviceInfo(id: 10, uid: "00-00-5E-00-53-01:input", name: "Placeholder Buds", transport: .bluetooth)
    let builtIn = InputDeviceInfo(id: 2, uid: "BuiltInMicrophoneDevice", name: "MacBook Microphone", transport: .builtIn)
    let usb = InputDeviceInfo(id: 5, uid: "usb-placeholder", name: "USB Mic", transport: .usb)
    let virt = InputDeviceInfo(id: 6, uid: "virtual-placeholder", name: "Virtual", transport: .virtual)

    func testSwitchesAwayFromBluetooth() {
        let s = SettingsStore()
        XCTAssertEqual(MicPolicy.replacement(current: bt, inputs: [virt, usb, builtIn, bt], settings: s), builtIn)
        XCTAssertEqual(MicPolicy.replacement(current: bt, inputs: [virt, usb, bt], settings: s), usb)
        XCTAssertEqual(MicPolicy.replacement(current: bt, inputs: [virt, usb, builtIn, bt], settings: s, preferredUID: "usb-placeholder"), usb)
        XCTAssertNil(MicPolicy.replacement(current: bt, inputs: [bt], settings: s))
    }

    func testHeadsetMicPresence() {
        XCTAssertTrue(MicPolicy.headsetMicPresent([builtIn, bt]))
        XCTAssertFalse(MicPolicy.headsetMicPresent([builtIn, usb, virt]))
        XCTAssertFalse(MicPolicy.headsetMicPresent([]))
        var gone = bt
        gone.isAlive = false
        XCTAssertFalse(MicPolicy.headsetMicPresent([builtIn, gone]))
    }

    func testLeavesNonBluetoothAndRespectsSetting() {
        var s = SettingsStore()
        XCTAssertNil(MicPolicy.replacement(current: usb, inputs: [usb, builtIn], settings: s))
        s.global.blockHeadsetMic = false
        XCTAssertNil(MicPolicy.replacement(current: bt, inputs: [builtIn, bt], settings: s))
    }
}

final class OutputDevicePolicyTests: XCTestCase {
    func testBluetoothAndUSBAct() {
        XCTAssertTrue(OutputDevicePolicy.shouldAct(name: "AirPods Pro", transport: .bluetooth))
        XCTAssertTrue(OutputDevicePolicy.shouldAct(name: "Some Buds", transport: .bluetoothLE))
        XCTAssertTrue(OutputDevicePolicy.shouldAct(name: "USB Headphones", transport: .usb))
    }

    func testDisplayAndSoftwareDoNotAct() {
        XCTAssertFalse(OutputDevicePolicy.shouldAct(name: "Display Audio", transport: .display))
        XCTAssertFalse(OutputDevicePolicy.shouldAct(name: "BlackHole", transport: .virtual))
        XCTAssertFalse(OutputDevicePolicy.shouldAct(name: "Aggregate", transport: .aggregate))
        XCTAssertFalse(OutputDevicePolicy.shouldAct(name: "Unknown", transport: .unknown))
    }

    func testBuiltInSpeakersDoNotAct() {
        XCTAssertFalse(OutputDevicePolicy.shouldAct(name: "MacBook Pro Speakers", transport: .builtIn))
        XCTAssertFalse(OutputDevicePolicy.shouldAct(name: "Haut-parleurs MacBook Pro", transport: .builtIn))
    }

    func testBuiltInJackActs() {
        XCTAssertTrue(OutputDevicePolicy.shouldAct(name: "MacBook Pro Headphones", transport: .builtIn))
        XCTAssertTrue(OutputDevicePolicy.shouldAct(name: "MacBook Pro Jack", transport: .builtIn))
        XCTAssertTrue(OutputDevicePolicy.shouldAct(name: "Casque USB", transport: .builtIn))
    }

    func testBuiltInAmbiguousDoesNotAct() {
        // When the name does not mention speakers or a headphone, do not act (safer).
        XCTAssertFalse(OutputDevicePolicy.shouldAct(name: "MacBook Pro", transport: .builtIn))
    }

    func testRawTransportMapping() {
        // Values of the CoreAudio kAudioDeviceTransportType… constants (four-character codes).
        XCTAssertEqual(OutputTransport.fourCC("bltn"), 1_651_274_862)
        XCTAssertEqual(OutputTransport(rawValue: 1_651_274_862), .builtIn)       // 'bltn'
        XCTAssertEqual(OutputTransport(rawValue: 1_970_496_032), .usb)           // 'usb '
        XCTAssertEqual(OutputTransport(rawValue: 1_751_412_073), .display)       // 'hdmi'
        XCTAssertEqual(OutputTransport(rawValue: 1_685_090_932), .display)       // 'dprt'
        XCTAssertEqual(OutputTransport(rawValue: 1_651_275_109), .bluetooth)     // 'blue'
        XCTAssertEqual(OutputTransport(rawValue: 1_651_271_009), .bluetoothLE)   // 'blea'
        XCTAssertEqual(OutputTransport(rawValue: 1_986_622_068), .virtual)       // 'virt'
        XCTAssertEqual(OutputTransport(rawValue: 1_634_300_528), .network)       // 'airp'
        XCTAssertEqual(OutputTransport(rawValue: 1_735_554_416), .aggregate)     // 'grup'
        XCTAssertEqual(OutputTransport(rawValue: 1_953_002_862), .unknown)       // 'thun'
        XCTAssertEqual(OutputTransport(rawValue: 0), .unknown)
        // The small numbers used before this fix are not CoreAudio values.
        XCTAssertEqual(OutputTransport(rawValue: 6), .unknown)
    }
}

final class LimiterDisplayTests: XCTestCase {
    func testVolumePercent() {
        // 85 dB target, 100 dB calibration: volume cap at -15 dB → ~42 %.
        let p85 = LimiterDisplay.volumePercent(targetDB: 85, calibratedMaxDB: 100)
        XCTAssertEqual(p85, 42.17, accuracy: 0.5)
        // 100 dB target, 100 dB calibration: full volume → 100 %.
        XCTAssertEqual(LimiterDisplay.volumePercent(targetDB: 100, calibratedMaxDB: 100), 100, accuracy: 0.01)
        // 60 dB target, 100 dB calibration: -40 dB → 10 %.
        XCTAssertEqual(LimiterDisplay.volumePercent(targetDB: 60, calibratedMaxDB: 100), 10, accuracy: 0.01)
        // Above calibration: clamped to 100 %.
        XCTAssertEqual(LimiterDisplay.volumePercent(targetDB: 110, calibratedMaxDB: 100), 100, accuracy: 0.01)
    }

    func testRiskCategory() {
        XCTAssertEqual(LimiterDisplay.riskCategory(targetDB: 75), .safe)
        XCTAssertEqual(LimiterDisplay.riskCategory(targetDB: 80), .safe)
        XCTAssertEqual(LimiterDisplay.riskCategory(targetDB: 81), .loud)
        XCTAssertEqual(LimiterDisplay.riskCategory(targetDB: 90), .loud)
        XCTAssertEqual(LimiterDisplay.riskCategory(targetDB: 91), .risky)
        XCTAssertEqual(LimiterDisplay.riskCategory(targetDB: 110), .risky)
    }

    func testThresholdsAreDocumented() {
        XCTAssertEqual(RiskCategory.safeMaxDB, 80)
        XCTAssertEqual(RiskCategory.loudMaxDB, 90)
    }

    /// The new default applies to new settings only: a stored value is kept.
    func testAStoredLimitIsKept() throws {
        XCTAssertEqual(AudioSettings().defaultTargetDB, 80)
        var store = SettingsStore()
        store.global.defaultTargetDB = 85
        XCTAssertEqual(SettingsStore.decoded(from: try store.encoded()).global.defaultTargetDB, 85)
    }
}

final class HeadphoneDetectionTests: XCTestCase {
    func testDetectsAirRepsByService() {
        XCTAssertEqual(HeadphoneDetection.detect(name: "Some Buds", services: [HeadphoneDetection.airRepsService]), .airReps)
    }

    func testDetectsNothingByService() {
        XCTAssertEqual(HeadphoneDetection.detect(name: "Some Buds", services: [HeadphoneDetection.nothingService]), .nothing)
    }

    func testDetectsAirRepsByName() {
        XCTAssertEqual(HeadphoneDetection.detect(name: "AirReps Pro", services: []), .airReps)
        XCTAssertEqual(HeadphoneDetection.detect(name: "Airoha Buds", services: []), .airReps)
    }

    func testDetectsNothingByName() {
        XCTAssertEqual(HeadphoneDetection.detect(name: "Nothing Ear", services: []), .nothing)
        XCTAssertEqual(HeadphoneDetection.detect(name: "CMF Buds", services: []), .nothing)
    }

    func testUnknown() {
        XCTAssertEqual(HeadphoneDetection.detect(name: "Some Buds", services: []), .unknown)
        XCTAssertEqual(HeadphoneDetection.detect(name: "", services: []), .unknown)
    }

    func testServiceTakesPrecedenceOverName() {
        // The service UUID is the most reliable signal.
        XCTAssertEqual(HeadphoneDetection.detect(name: "Nothing Ear", services: [HeadphoneDetection.airRepsService]), .airReps)
    }
}
