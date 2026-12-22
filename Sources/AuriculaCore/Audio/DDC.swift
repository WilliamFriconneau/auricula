// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// DDC/CI commands over I2C for the volume (VCP 0x62) and mute (VCP 0x8D) features of a
/// monitor, and the reply a monitor sends. The packet format follows the DDC/CI specification
/// as implemented by m1ddc (MIT, https://github.com/waydabber/m1ddc) and
/// MonitorControl (MIT, https://github.com/MonitorControl/MonitorControl); see NOTICE.md.
/// Pure data handling: no I/O, fully unit tested.
public enum DDC {
    /// Virtual Control Panel codes used by Auricula.
    public enum VCP {
        public static let volume: UInt8 = 0x62
        public static let mute: UInt8 = 0x8D
    }

    /// Values of VCP 0x8D. Restoring the sound is 2, not 0.
    public enum Mute {
        public static let on: UInt16 = 1
        public static let off: UInt16 = 2
    }

    /// I2C addresses. A command goes to the display's chip address and starts with an
    /// "input address"; most monitors expect 0x51, a few 0x50.
    public enum Address {
        public static let chipDefault: UInt32 = 0x37
        /// Macs whose display proxy chip is an MCDP29xx answer on this address instead.
        public static let chipMCDP29XX: UInt32 = 0xB7
        public static let inputDefault: UInt8 = 0x51
        public static let inputAlternate: UInt8 = 0x50
    }

    /// Bytes of a "Get VCP Feature" command.
    public static func readPacket(vcp: UInt8, inputAddress: UInt8 = Address.inputDefault) -> [UInt8] {
        [0x82, 0x01, vcp, 0x6E ^ inputAddress ^ 0x82 ^ 0x01 ^ vcp]
    }

    /// Bytes of a "Set VCP Feature" command.
    public static func writePacket(vcp: UInt8, value: UInt16,
                                   inputAddress: UInt8 = Address.inputDefault) -> [UInt8] {
        let hi = UInt8(value >> 8), lo = UInt8(value & 0xFF)
        return [0x84, 0x03, vcp, hi, lo,
                0x6E ^ inputAddress ^ 0x84 ^ 0x03 ^ vcp ^ hi ^ lo]
    }

    /// What a monitor answered to a "Get VCP Feature" command.
    public enum Reply: Equatable, Sendable {
        /// A value the display reports: current, and the maximum it accepts.
        case value(current: UInt16, maximum: UInt16)
        /// The display answers DDC/CI but does not support this feature.
        case unsupported
        /// Empty, echoed, shifted or corrupt: not a usable answer.
        case invalid
    }

    /// Reads a "Get VCP Feature Reply": source 0x6E, length 0x88, opcode 0x02, result, VCP code,
    /// type, maximum (2 bytes big-endian), current (2 bytes big-endian), then a checksum
    /// (0x50 XOR of every byte before it). An empty buffer, an echo of the request or a shifted
    /// reply is invalid. Result 0x01 means the feature is not supported. Some displays answer
    /// with the I2C sub-address where the length byte belongs, while the checksum still covers
    /// the real length byte (seen on LG displays); such a reply is accepted.
    public static func parseReply(_ bytes: [UInt8], vcp: UInt8,
                                  inputAddress: UInt8 = Address.inputDefault) -> Reply {
        guard bytes.count >= 11 else { return .invalid }
        let b = bytes
        guard b[0] == 0x6E, b[2] == 0x02, b[4] == vcp else { return .invalid }
        guard b[1] == 0x88 || b[1] == inputAddress else { return .invalid }
        var checksum = UInt8(0x50 ^ 0x6E ^ 0x88)
        for i in 2...9 { checksum ^= b[i] }
        guard checksum == b[10] else { return .invalid }
        switch b[3] {
        case 0x00:
            return .value(current: UInt16(b[8]) << 8 | UInt16(b[9]),
                          maximum: UInt16(b[6]) << 8 | UInt16(b[7]))
        case 0x01: return .unsupported
        default: return .invalid
        }
    }

    /// Volume on the 0...1 scale the interface uses, from the raw value a display reports.
    public static func normalizedVolume(current: UInt16, maximum: UInt16) -> Double? {
        guard maximum > 0 else { return nil }
        return min(1, max(0, Double(current) / Double(maximum)))
    }

    /// Raw value to send for a volume on the 0...1 scale.
    public static func rawVolume(_ normalized: Double, maximum: UInt16) -> UInt16 {
        guard maximum > 0 else { return 0 }
        return UInt16((min(1, max(0, normalized)) * Double(maximum)).rounded())
    }
}
