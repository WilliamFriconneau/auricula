// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class RaceFrameTests: XCTestCase {
    func testCheckDeviceEncoding() {
        XCTAssertEqual(YFY.checkDeviceRequest().encoded().hexString, "05 5a 09 00 00 21 09 44 45 56 49 43 45")
    }

    func testReadSettingsAndWriteEncoding() {
        XCTAssertEqual(YFY.readSettingsRequest().encoded().hexString, "05 5a 03 00 00 21 0a")
        XCTAssertEqual(YFY.writeSettingRequest(id: 9, value: 3).encoded().hexString, "05 5a 08 00 00 21 0f 09 00 00 03 00")
    }

    func testNVKeyRequests() {
        XCTAssertEqual(YFY.nvkeyReadRequest(0xFC06, maxLength: 64).encoded().hexString, "05 5a 06 00 00 0a 06 fc 40 00")
        let r = RaceFrame(type: .response, command: 0x0A00, payload: [3, 0, 0x31, 0x2E, 0x32])
        XCTAssertEqual(YFY.nvkeyData(r).map(YFY.decodeText), "1.2")
    }

    func testParserFragmentsAndResync() {
        var p = RaceStreamParser()
        let a = RaceFrame(type: .response, command: 0x2100, payload: [0x0A, 1, 2, 0]).encoded()
        let b = RaceFrame(type: .indication, command: 0x2100, payload: [0x0D, 0x08, 2]).encoded()
        XCTAssertEqual(p.feed([0xAA, 0x05, 0x99] + Array(a.prefix(3))).count, 0)
        let frames = p.feed(Array(a.dropFirst(3)) + b)
        XCTAssertEqual(frames.count, 2)
        XCTAssertEqual(frames[0].payload, [0x0A, 1, 2, 0])
        XCTAssertEqual(frames[1].type, .indication)
    }

    func testParserRejectsBadLengthAndFOTAHeader() {
        var p = RaceStreamParser()
        // Length 0x2000 > 4096, then FOTA header 0x15, then a valid frame.
        let good = RaceFrame(type: .response, command: 0x0A00, payload: [0, 0]).encoded()
        let frames = p.feed([0x05, 0x5B, 0x00, 0x20, 0x15, 0x5B, 0x02, 0x00, 0x00, 0x1C] + good)
        XCTAssertEqual(frames, [RaceFrame(type: .response, command: 0x0A00, payload: [0, 0])])
    }

    func testCheckDeviceParsing() {
        let p: [UInt8] = [0x09, 0x91, 0x8C, 0, 0, 0x62, 0x02, 0x01, 0, 0x50, 0xD5, 0x40, 0x85]
        let info = CheckDeviceInfo(payload: p)!
        XCTAssertEqual(info.projectId, 0x91)
        XCTAssertTrue(info.flags1.contains(.newProtocol))
        XCTAssertTrue(info.flags1.contains(.battery))
        XCTAssertTrue(info.flags1.contains(.gameMode))
        XCTAssertEqual(info.chipCode, 0x62)
        XCTAssertEqual(info.battery?.right, EarbudLevel(byte: 0x50))
        XCTAssertEqual(info.battery?.left?.percent, 85)
        XCTAssertEqual(info.battery?.left?.charging, true)
        XCTAssertEqual(info.battery?.caseLevel?.percent, 64)
        XCTAssertEqual(info.battery?.bothConnected, true)
        XCTAssertEqual(info.battery?.leftIsPrimary, true)
        XCTAssertNil(CheckDeviceInfo(payload: [0x0A, 1, 2, 3, 4, 5, 6, 7]))
    }

    func testSettingsSnapshotValidity() {
        XCTAssertNil(YFYSettingsSnapshot(payload: [0x0A, 1, 1, 2]))      // byte 3 must be 0/1
        XCTAssertNil(YFYSettingsSnapshot(payload: [0x09, 1, 1, 0]))      // wrong sub-command
        let s = YFYSettingsSnapshot(payload: [0x0A, 1, 0xFF, 0, 0xFF])!
        XCTAssertEqual(s[1], 1)
        XCTAssertNil(s[2])
        XCTAssertNil(s[30])
    }

    func testEqPresetNibbles() {
        XCTAssertEqual(YFYEqPreset(byte: 0x52), YFYEqPreset(byte: 0x52))
        XCTAssertEqual(YFYEqPreset(byte: 0x52).index, 2)
        XCTAssertEqual(YFYEqPreset(byte: 0x52).count, 5)
        XCTAssertEqual(YFYEqPreset(byte: 0x01).count, 3)
    }

    func testLegacyWritePadsTo38() {
        let s = YFYSettingsSnapshot(payload: [0x0A, 1, 0, 0, 1])!
        let f = YFY.legacyWriteRequest(snapshot: s, id: 4, value: 3)
        XCTAssertEqual(f.payload.count, 38)
        XCTAssertEqual(f.payload[0], 0x0B)
        XCTAssertEqual(f.payload[4], 3)
    }
}

final class RacePolicyTests: XCTestCase {
    func testAllowList() throws {
        XCTAssertNoThrow(try RaceCommandPolicy.validate(YFY.checkDeviceRequest()))
        XCTAssertNoThrow(try RaceCommandPolicy.validate(YFY.nvkeyReadRequest(NVKey.firmwareVersion)))
        XCTAssertThrowsError(try RaceCommandPolicy.validate(.request(0x1C00, [0])))         // FOTA range
        XCTAssertThrowsError(try RaceCommandPolicy.validate(.request(0x0E03, [0])))         // realtime PEQ, not exposed
        XCTAssertThrowsError(try RaceCommandPolicy.validate(.request(0x2C01, [0, 1, 2])))   // find me, not exposed
        XCTAssertThrowsError(try RaceCommandPolicy.validate(.request(0x2100, [0x0D])))
        XCTAssertThrowsError(try RaceCommandPolicy.validate(YFY.nvkeyWriteRequest(NVKey.firmwareVersion, data: [1])))
        XCTAssertThrowsError(try RaceCommandPolicy.validate(YFY.nvkeyWriteRequest(0xFB01, data: [1])))  // serial
        XCTAssertNoThrow(try RaceCommandPolicy.validate(YFY.nvkeyWriteRequest(NVKey.nameClassic, data: [0x41])))
    }

    func testRelayIsCheckedRecursively() {
        let bad = YFY.relayRequest(partner: (5, 6), inner: .request(0x1C00, [0]))
        XCTAssertThrowsError(try RaceCommandPolicy.validate(bad))
        let ok = YFY.relayRequest(partner: (5, 6), inner: YFY.nvkeyReadRequest(NVKey.nameClassic))
        XCTAssertNoThrow(try RaceCommandPolicy.validate(ok))
        XCTAssertFalse(RaceCommandPolicy.isWrite(ok))
        XCTAssertTrue(RaceCommandPolicy.isWrite(YFY.relayRequest(partner: (5, 6), inner: YFY.nvkeyWriteRequest(NVKey.nameClassic, data: [0x41]))))
    }

    func testPartnerQuery() {
        let r = RaceFrame(type: .response, command: 0x0D00, payload: [4, 1, 5, 6])
        XCTAssertEqual(YFY.partner(fromQuery: r)?.id, 6)
    }
}

final class RaceGuardTests: XCTestCase {
    let known = CheckDeviceInfo(payload: [0x09, 0x91, 0x8C, 0, 0, 0x62, 1, 0])!
    let unknown = CheckDeviceInfo(payload: [0x09, 0x42, 0x8C, 0, 0, 0x62, 1, 0])!
    let snap = YFYSettingsSnapshot(payload: [0x0A, 1, 0xFF, 0, 1, 2, 0, 0, 1, 2, 0x30, 0])!

    func testNoWriteWithoutReads() {
        var g = RaceWriteGuard()
        XCTAssertThrowsError(try g.authorize(.ancMode, value: 2)) { XCTAssertEqual($0 as? RaceGuardError, .noCheckDevice) }
        g.record(checkDevice: known)
        XCTAssertThrowsError(try g.authorize(.ancMode, value: 2)) { XCTAssertEqual($0 as? RaceGuardError, .noValidSettingsRead) }
        g.record(settings: snap)
        XCTAssertEqual(try g.authorize(.ancMode, value: 2), .setting)
    }

    func testUnknownModelIsReadOnly() {
        var g = RaceWriteGuard()
        g.record(checkDevice: unknown)
        g.record(settings: snap)
        XCTAssertTrue(g.isReadOnly)
        XCTAssertThrowsError(try g.authorize(.ancMode, value: 2)) {
            XCTAssertEqual($0 as? RaceGuardError, .unknownModel(projectId: 0x42))
        }
    }

    func testWriteConsumesTheRead() {
        var g = RaceWriteGuard()
        g.record(checkDevice: known)
        g.record(settings: snap)
        XCTAssertNoThrow(try g.authorize(.ancMode, value: 3))
        g.invalidateAfterWrite()
        XCTAssertThrowsError(try g.authorize(.ancMode, value: 3))
    }

    func testValuesAndCapabilities() {
        var g = RaceWriteGuard()
        g.record(checkDevice: CheckDeviceInfo(payload: [0x09, 0x91, 0x80, 0, 0, 0x62, 1, 0])!) // no game mode bit
        g.record(settings: snap)
        XCTAssertThrowsError(try g.authorize(.ancMode, value: 9))
        XCTAssertThrowsError(try g.authorize(.gameMode, value: 1))
        XCTAssertThrowsError(try g.authorize(.eqPreset, value: 3))   // only 3 presets: 0...2
        XCTAssertNoThrow(try g.authorize(.eqPreset, value: 2))
        XCTAssertNoThrow(try g.authorize(.longPressLeft, value: 11))
        XCTAssertThrowsError(try g.authorize(.longPressLeft, value: 12))
        // Byte 2 (unused) is 0xFF; byte 12 is beyond the array: unsupported.
        XCTAssertThrowsError(try g.authorize(.tripleTapLeft, value: 1)) {
            XCTAssertEqual($0 as? RaceGuardError, .unsupportedSetting(12))
        }
    }

    func testLegacyModeWhenFlagClear() {
        var g = RaceWriteGuard()
        g.record(checkDevice: CheckDeviceInfo(payload: [0x09, 0x92, 0x0C, 0, 0, 0x62, 1, 0])!)
        g.record(settings: snap)
        XCTAssertEqual(try g.authorize(.ancMode, value: 1), .legacy)
    }

    func testProject0AFInCatalog() {
        let model = RaceModelCatalog.known[0xAF]
        XCTAssertNotNil(model)
        XCTAssertEqual(model?.ancSceneLabels, ["Traffic", "Indoor", "Meditation"])
    }
}

final class RaceDeviceTests: XCTestCase {
    func testUnknownModelNeverSendsAWrite() async throws {
        let fake = FakeRaceDevice(projectId: 0x42)
        let dev = RaceDevice(transport: fake)
        let state = try await dev.readAll()
        XCTAssertTrue(dev.isReadOnly)
        XCTAssertNotNil(state.readOnlyReason)
        XCTAssertEqual(state.firmwareVersion, "1.0.0")
        XCTAssertEqual(state.battery?.right?.percent, 80)
        do { try await dev.write(.ancMode, value: 3); XCTFail("write must be refused") } catch {}
        do { try await dev.rename(to: "New"); XCTFail("rename must be refused") } catch {}
        XCTAssertTrue(fake.sentWrites.isEmpty)
    }

    func testWriteBeforeReadIsRefused() async {
        let fake = FakeRaceDevice(projectId: 0x91)
        let dev = RaceDevice(transport: fake)
        do { try await dev.write(.ancMode, value: 3); XCTFail("write must be refused") } catch {
            XCTAssertEqual(error as? RaceGuardError, .noCheckDevice)
        }
        XCTAssertTrue(fake.received.isEmpty)
    }

    func testClientRefusesUnarmedWriteFrames() async throws {
        let fake = FakeRaceDevice(projectId: 0x91)
        let dev = RaceDevice(transport: fake)
        try await dev.readAll()
        do { _ = try await dev.client.transact(YFY.writeSettingRequest(id: 9, value: 3)); XCTFail("must throw") } catch {}
        XCTAssertTrue(fake.sentWrites.isEmpty)
    }

    func testKnownModelWriteThenReRead() async throws {
        let fake = FakeRaceDevice(projectId: 0x91)
        let dev = RaceDevice(transport: fake)
        dev.settleDelay = 0
        try await dev.readAll()
        XCTAssertFalse(dev.isReadOnly)
        try await dev.write(.ancMode, value: 3)
        XCTAssertEqual(dev.state.settings?[9], 3)
        let subs = fake.received.filter { $0.command == RaceCommand.vendor }.map { $0.payload[0] }
        XCTAssertEqual(subs, [0x09, 0x0A, 0x0F, 0x0A])
        XCTAssertEqual(fake.sentWrites.count, 1)
    }

    func testRenameWritesBothEarbudsAndRereads() async throws {
        let fake = FakeRaceDevice(projectId: 0x91)
        let dev = RaceDevice(transport: fake)
        try await dev.readAll()
        try await dev.rename(to: "Test Buds")
        XCTAssertEqual(fake.name, "Test Buds")
        XCTAssertEqual(fake.partnerName, "Test Buds")
        XCTAssertEqual(dev.state.name, "Test Buds")
        XCTAssertEqual(fake.sentWrites.count, 2)
    }

    func testProject0xAFIsKnownAndWritable() async throws {
        let fake = FakeRaceDevice(projectId: 0xAF, flags1: 0x80 | 0x04 | 0x08 | 0x10 | 0x20)
        var s = [UInt8](repeating: 0xFF, count: 38)
        s[0] = 0x0A
        s[1] = 1      // ear detection
        s[3] = 0      // popup: show
        s[4] = 1; s[5] = 1
        s[6] = 1; s[7] = 1
        s[8] = 1      // scene
        s[9] = 2      // ANC on
        s[10] = 0x30  // EQ
        s[14] = 1     // five tap L
        s[15] = 1     // five tap R
        s[16] = 1     // wind noise
        s[20] = 2     // head tracking: head-tracked
        s[36] = 1     // multipoint: on
        fake.settings = s
        let dev = RaceDevice(transport: fake)
        dev.settleDelay = 0
        try await dev.readAll()
        XCTAssertEqual(dev.state.checkDevice?.projectId, 0xAF)
        XCTAssertFalse(dev.isReadOnly)
        let snap = dev.state.settings!
        XCTAssertTrue(snap.isSupported(YFYSetting.popup))
        XCTAssertTrue(snap.isSupported(YFYSetting.windNoise))
        XCTAssertTrue(snap.isSupported(YFYSetting.multipoint))
        XCTAssertTrue(snap.isSupported(YFYSetting.headTracking))
        XCTAssertTrue(snap.isSupported(YFYSetting.fiveTapLeft))
        XCTAssertTrue(snap.isSupported(YFYSetting.fiveTapRight))
        // Write the popup (hide it) and confirm the read-back.
        try await dev.write(YFYSetting.popup, value: 1)
        XCTAssertEqual(dev.state.settings?[3], 1)
        let subs = fake.received.filter { $0.command == RaceCommand.vendor }.map { $0.payload[0] }
        XCTAssertTrue(subs.contains(0x0F))
    }
}
