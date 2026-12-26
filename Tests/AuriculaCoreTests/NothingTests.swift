// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class NothingFrameTests: XCTestCase {
    func testCRCStandardCheckValue() {
        // CRC-16/MODBUS check value for "123456789".
        XCTAssertEqual(CRC16Modbus.checksum(Array("123456789".utf8)), 0x4B37)
    }

    func testPublishedFirmwareReadFrame() {
        // Published capture: 55 60 01 42 c0 00 00 03 -> CRC bytes e0 d1.
        let f = NothingFrame(command: NothingCommand.readFirmware, opId: 3)
        XCTAssertEqual(f.encoded().hexString, "55 60 01 42 c0 00 00 03 e0 d1")
    }

    func testWriteEncodings() {
        XCTAssertEqual(NothingEncode.anc(.transparency), [0x01, 0x07, 0x00])
        XCTAssertEqual(NothingEncode.inEar(true), [0x01, 0x01, 0x01])
        XCTAssertEqual(NothingEncode.lowLatency(false), [0x02, 0x00])
        XCTAssertEqual(NothingFrame.responseCommand(for: 0xF041), 0x7041)
    }

    func testParserHandlesNotificationWithoutCRC() {
        var p = NothingStreamParser()
        let frames = p.feed(bytes(fromHex: "55 00 01 0d e0 02 00 00 01 00")!)
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames[0].command, 0xE00D)
        XCTAssertEqual(frames[0].payload, [0x01, 0x00])
        XCTAssertTrue(frames[0].isNotification)
    }

    func testParserDropsBadCRCAndResyncs() {
        var p = NothingStreamParser()
        var bad = NothingFrame(command: 0x4007, opId: 1, payload: [1, 2, 0x50]).encoded()
        bad[bad.count - 1] ^= 0xFF
        let good = NothingFrame(command: 0x4042, opId: 2, payload: Array("1.0".utf8)).encoded()
        let frames = p.feed(bad + good)
        XCTAssertEqual(frames.map(\.command), [0x4042])
        XCTAssertEqual(p.crcErrors, 1)
    }

    func testParserSixteenBitLength() {
        var p = NothingStreamParser()
        let payload = [UInt8](repeating: 0x41, count: 300)
        let enc = NothingFrame(command: 0x4042, opId: 9, payload: payload).encoded()
        XCTAssertEqual(p.feed(Array(enc.prefix(100))).count, 0)
        XCTAssertEqual(p.feed(Array(enc.dropFirst(100))).first?.payload.count, 300)
    }

    func testDecoders() {
        let b = NothingDecode.battery([3, 2, 0x50, 3, 0xD5, 4, 0x40])!
        XCTAssertEqual(b.map(\.percent), [80, 85, 64])
        XCTAssertEqual(b[1].charging, true)
        XCTAssertEqual(b[2].part, .caseBox)
        XCTAssertNil(NothingDecode.battery([3, 2, 0x50]))
        // Published example: transparency + an intensity triplet that must not change the mode.
        XCTAssertEqual(NothingDecode.anc(bytes(fromHex: "01 07 00 02 04 00")!, previous: nil), .transparency)
        XCTAssertEqual(NothingDecode.anc([2, 3, 0], previous: .anc(level: 1)), .anc(level: 1))
        XCTAssertEqual(NothingDecode.anc([1, 5, 0], previous: nil), .off)
        XCTAssertEqual(NothingDecode.inEar([1, 1, 0]), false)
    }

    func testCatalog() {
        XCTAssertEqual(NothingCatalog.model(fastPairId: "c19ecd")?.base, "B170")
        XCTAssertEqual(NothingCatalog.fastPairModelId(fromFirstFrame: [0, 0, 0, 0, 0xC1, 0x9E, 0xCD]), "C19ECD")
        XCTAssertEqual(NothingCatalog.model(base: "B172")?.eqFamily, .cmf)
        XCTAssertEqual(NothingCatalog.model(base: "B174")?.supportedANCModes, [])
        let ear1 = NothingCatalog.model(base: "B181")!   // ancLevel 53 = 0x35
        XCTAssertTrue(ear1.supportedANCModes.contains(.transparency))
        XCTAssertFalse(ear1.supportedANCModes.contains(.mid))
        XCTAssertNil(NothingCatalog.model(fastPairId: "000000"))
    }
}

final class NothingGuardTests: XCTestCase {
    func testGuardRules() {
        var g = NothingWriteGuard(model: nil)
        XCTAssertThrowsError(try g.authorize(NothingCommand.writeANC)) { XCTAssertEqual($0 as? NothingGuardError, .unknownModel) }
        XCTAssertNoThrow(try g.authorize(NothingCommand.readANC))
        XCTAssertThrowsError(try g.authorize(0xF014))     // ear tip test: not allowed
        g.model = NothingCatalog.model(base: "B170")
        XCTAssertThrowsError(try g.authorize(NothingCommand.writeANC)) {
            XCTAssertEqual($0 as? NothingGuardError, .readRequired(NothingCommand.readANC))
        }
        g.recordRead(NothingCommand.readANC)
        XCTAssertNoThrow(try g.authorize(NothingCommand.writeANC))
        g.consume(write: NothingCommand.writeANC)
        XCTAssertThrowsError(try g.authorize(NothingCommand.writeANC))
    }

    func testUnknownModelDeviceSendsNoWrite() async throws {
        let fake = FakeNothingDevice()
        let dev = NothingDevice(transport: fake, model: nil)
        dev.readSpacing = 0
        let st = try await dev.readAll()
        XCTAssertEqual(st.firmware, "1.0.1.101")
        do { try await dev.setLowLatency(true); XCTFail("must refuse") } catch {}
        XCTAssertTrue(fake.writes.isEmpty)
    }

    func testKnownModelWriteAndConfirm() async throws {
        let fake = FakeNothingDevice()
        let dev = NothingDevice(transport: fake, model: NothingCatalog.model(base: "B170"))
        dev.readSpacing = 0
        do { try await dev.setANC(.transparency); XCTFail("must refuse before read") } catch {}
        XCTAssertTrue(fake.writes.isEmpty)
        try await dev.readAll()
        XCTAssertEqual(dev.state.anc, .off)
        try await dev.setANC(.transparency)
        XCTAssertEqual(dev.state.anc, .transparency)
        try await dev.setEQ(3)
        XCTAssertEqual(dev.state.eqIndex, 3)
        XCTAssertEqual(fake.writes.count, 2)
    }
}

final class NothingEqualizerTests: XCTestCase {
    /// Nothing Ear: four presets, 0 to 3.
    private let ear = NothingCatalog.model(base: "B171")!
    /// CMF Buds Pro 2: listening modes, 1 to 5.
    private let cmf = NothingCatalog.model(base: "B172")!

    func testAKnownPresetIsNamed() {
        XCTAssertEqual(ear.equalizer(0), .preset(0, "Balanced"))
        XCTAssertEqual(ear.equalizer(3), .preset(3, "More bass"))
        XCTAssertEqual(cmf.equalizer(5), .preset(5, "Classical"))
    }

    func testASettingAuriculaDidNotMakeComesFromThePhoneApp() {
        // A Nothing Ear knows four presets: nothing else can be set from Auricula.
        XCTAssertEqual(ear.equalizer(7), .setOutsideAuricula(7))
        XCTAssertTrue(EqualizerStacking.warns(ear.equalizer(7)))
        XCTAssertTrue(EqualizerStacking.warns(.setOutsideAuricula(0)))
    }

    func testNoWarningForAKnownPresetNorBeforeReading() {
        XCTAssertFalse(EqualizerStacking.warns(ear.equalizer(1)))
        XCTAssertEqual(ear.equalizer(nil), .unread)
        XCTAssertFalse(EqualizerStacking.warns(.unread))
    }

    /// Neutral: Nothing's "Balanced" preset. Non-neutral: every other named preset on both
    /// families, and a setting left by the phone app. Unread: no value from the device yet.
    func testEffectIsNeutralNonNeutralOrUnread() {
        XCTAssertEqual(EqualizerStacking.effect(ear.equalizer(0)), .neutral)
        XCTAssertEqual(EqualizerStacking.effect(ear.equalizer(1)), .modifiesSound)
        XCTAssertEqual(EqualizerStacking.effect(ear.equalizer(2)), .modifiesSound)
        XCTAssertEqual(EqualizerStacking.effect(ear.equalizer(3)), .modifiesSound)
        XCTAssertEqual(EqualizerStacking.effect(cmf.equalizer(1)), .modifiesSound)
        XCTAssertEqual(EqualizerStacking.effect(cmf.equalizer(5)), .modifiesSound)
        XCTAssertEqual(EqualizerStacking.effect(ear.equalizer(7)), .modifiesSound)
        XCTAssertEqual(EqualizerStacking.effect(.setOutsideAuricula(0)), .modifiesSound)
        XCTAssertEqual(EqualizerStacking.effect(.unread), .unread)
        XCTAssertEqual(EqualizerStacking.effect(ear.equalizer(nil)), .unread)
        XCTAssertEqual(EqualizerStacking.effect(cmf.equalizer(nil)), .unread)
    }
}
