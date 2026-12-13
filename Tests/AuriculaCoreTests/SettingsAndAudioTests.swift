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

    func testGlobalByDefaultOverridePerDevice() {
        var store = SettingsStore()
        let a = DeviceKey(coreAudioUID: "00-00-5E-00-53-01:output")
        let b = DeviceKey(coreAudioUID: "00-00-5E-00-53-02:output")
        store.global.targetDB = 80
        store.global.blockHeadsetMic = true
        XCTAssertEqual(store.resolved(for: a).targetDB, 80)
        store.update(a) { $0.targetDB = 75; $0.blockHeadsetMic = false }
        XCTAssertEqual(store.resolved(for: a).targetDB, 75)
        XCTAssertFalse(store.resolved(for: a).blockHeadsetMic)
        XCTAssertEqual(store.resolved(for: b).targetDB, 80)
        XCTAssertTrue(store.resolved(for: b).blockHeadsetMic)
        XCTAssertEqual(store.resolved(for: nil), store.global)
        // A global change flows to devices that do not override that field.
        store.global.calibratedMaxDB = 110
        XCTAssertEqual(store.resolved(for: a).calibratedMaxDB, 110)
        // Clearing every field removes the override.
        store.update(a) { $0 = SettingsOverride() }
        XCTAssertFalse(store.hasOverride(a))
    }

    func testRoundTrip() throws {
        var store = SettingsStore()
        let a = DeviceKey(coreAudioUID: "00-00-5E-00-53-01:output")
        store.update(a) { $0.limiterEnabled = true }
        store.names[a] = "Placeholder Headphones"
        let back = SettingsStore.decoded(from: try store.encoded())
        XCTAssertEqual(back, store)
        XCTAssertEqual(SettingsStore.decoded(from: Data("garbage".utf8)), SettingsStore())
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

    func testLeavesNonBluetoothAndRespectsOverride() {
        var s = SettingsStore()
        XCTAssertNil(MicPolicy.replacement(current: usb, inputs: [usb, builtIn], settings: s))
        s.update(DeviceKey(coreAudioUID: bt.uid)) { $0.blockHeadsetMic = false }
        XCTAssertNil(MicPolicy.replacement(current: bt, inputs: [builtIn, bt], settings: s))
        s.global.blockHeadsetMic = false
        s.clearOverride(DeviceKey(coreAudioUID: bt.uid))
        XCTAssertNil(MicPolicy.replacement(current: bt, inputs: [builtIn, bt], settings: s))
    }
}
