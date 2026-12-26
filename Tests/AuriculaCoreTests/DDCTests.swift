// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class DDCTests: XCTestCase {
    // A "Get VCP Feature Reply" for volume (0x62), current 37 of max 100, as a display sends it.
    static func reply(cur: UInt8, max: UInt8, vcp: UInt8 = 0x62, result: UInt8 = 0x00) -> [UInt8] {
        var bytes: [UInt8] = [0x6E, 0x88, 0x02, result, vcp, 0x01, 0x00, max, 0x00, cur]
        var checksum = UInt8(0x50 ^ 0x6E ^ 0x88)
        for i in 2...9 { checksum ^= bytes[i] }
        bytes.append(checksum)
        return bytes
    }

    func testReadPacketChecksum() {
        XCTAssertEqual(DDC.readPacket(vcp: 0x62), [0x82, 0x01, 0x62, UInt8(0x6E ^ 0x51 ^ 0x82 ^ 0x01 ^ 0x62)])
        XCTAssertEqual(DDC.readPacket(vcp: 0x8D, inputAddress: 0x50),
                       [0x82, 0x01, 0x8D, UInt8(0x6E ^ 0x50 ^ 0x82 ^ 0x01 ^ 0x8D)])
    }

    func testWritePacketChecksum() {
        XCTAssertEqual(DDC.writePacket(vcp: 0x62, value: 37),
                       [0x84, 0x03, 0x62, 0x00, 37, UInt8(0x6E ^ 0x51 ^ 0x84 ^ 0x03 ^ 0x62 ^ 0x00 ^ 37)])
        // A value above 255 keeps both bytes.
        XCTAssertEqual(Array(DDC.writePacket(vcp: 0x62, value: 0x0100)[3...4]), [0x01, 0x00])
    }

    func testParseReply() {
        XCTAssertEqual(DDC.parseReply(Self.reply(cur: 37, max: 100), vcp: 0x62),
                       .value(current: 37, maximum: 100))
        // Unsupported feature: result 0x01.
        XCTAssertEqual(DDC.parseReply(Self.reply(cur: 0, max: 0, result: 0x01), vcp: 0x62), .unsupported)
        // Wrong VCP code: not an answer to our question.
        XCTAssertEqual(DDC.parseReply(Self.reply(cur: 37, max: 100, vcp: 0x10), vcp: 0x62), .invalid)
        // Corrupt checksum.
        var bad = Self.reply(cur: 37, max: 100)
        bad[10] ^= 0xFF
        XCTAssertEqual(DDC.parseReply(bad, vcp: 0x62), .invalid)
        // Empty or short buffers.
        XCTAssertEqual(DDC.parseReply([], vcp: 0x62), .invalid)
        XCTAssertEqual(DDC.parseReply([0x6E], vcp: 0x62), .invalid)
        // An echo of the request is not a reply.
        XCTAssertEqual(DDC.parseReply(DDC.readPacket(vcp: 0x62), vcp: 0x62), .invalid)
    }

    func testParseReplyLGQuirk() {
        // Some displays answer with the I2C sub-address in place of the length byte, while the
        // checksum still covers the real length byte.
        var quirk = Self.reply(cur: 12, max: 100)
        quirk[1] = 0x51
        XCTAssertEqual(DDC.parseReply(quirk, vcp: 0x62), .value(current: 12, maximum: 100))
    }

    func testParseReplyShifted() {
        // A reply shifted by one byte (a stray byte before the source) is invalid.
        let shifted = [UInt8(0x00)] + Self.reply(cur: 37, max: 100)
        XCTAssertEqual(DDC.parseReply(shifted, vcp: 0x62), .invalid)
    }

    func testVolumeScales() {
        XCTAssertEqual(DDC.normalizedVolume(current: 37, maximum: 100) ?? -1, 0.37, accuracy: 0.001)
        XCTAssertEqual(DDC.normalizedVolume(current: 100, maximum: 100) ?? -1, 1, accuracy: 0.001)
        XCTAssertNil(DDC.normalizedVolume(current: 10, maximum: 0))
        XCTAssertEqual(DDC.rawVolume(0.37, maximum: 100), 37)
        XCTAssertEqual(DDC.rawVolume(1.5, maximum: 100), 100)
        XCTAssertEqual(DDC.rawVolume(-1, maximum: 100), 0)
        XCTAssertEqual(DDC.rawVolume(0.5, maximum: 200), 100)
    }
}
