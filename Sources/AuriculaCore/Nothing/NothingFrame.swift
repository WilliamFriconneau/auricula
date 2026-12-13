// SPDX-License-Identifier: GPL-3.0-or-later
//
// Nothing / CMF earbud control protocol. Built from protocol facts published by the
// community (frame layout, CRC, command ids); no code from AGPL projects is used.
//
// [0]=0x55 [1]=ctrl [2]=0x01 [3..4]=cmd u16 LE [5..6]=payload length u16 LE [7]=opId [8..]=payload [CRC lo, CRC hi]
// The CRC (CRC-16/MODBUS) is present when ctrl & 0x20 is set.
import Foundation

public enum CRC16Modbus {
    /// Poly 0x8005 reflected (0xA001), init 0xFFFF, refin/refout, xorout 0.
    public static func checksum<S: Sequence>(_ bytes: S) -> UInt16 where S.Element == UInt8 {
        var crc: UInt16 = 0xFFFF
        for b in bytes {
            crc ^= UInt16(b)
            for _ in 0..<8 {
                crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xA001 : crc >> 1
            }
        }
        return crc
    }
}

public struct NothingFrame: Equatable, Sendable, CustomStringConvertible {
    public static let sync: UInt8 = 0x55
    public static let ctrlRequest: UInt8 = 0x60
    public static let crcFlag: UInt8 = 0x20
    public static let maxPayload = 4096

    public var ctrl: UInt8
    public var command: UInt16
    public var opId: UInt8
    public var payload: [UInt8]

    public init(ctrl: UInt8 = NothingFrame.ctrlRequest, command: UInt16, opId: UInt8, payload: [UInt8] = []) {
        self.ctrl = ctrl
        self.command = command
        self.opId = opId
        self.payload = payload
    }

    public var hasCRC: Bool { ctrl & NothingFrame.crcFlag != 0 }

    public func encoded() -> [UInt8] {
        var out: [UInt8] = [NothingFrame.sync, ctrl, 0x01]
        out += [UInt8](uint16LE: command)
        out += [UInt8](uint16LE: UInt16(payload.count))
        out.append(opId)
        out += payload
        if hasCRC { out += [UInt8](uint16LE: CRC16Modbus.checksum(out)) }
        return out
    }

    /// Answer command for a request: cmd & 0x7FFF (0xC007 -> 0x4007).
    public static func responseCommand(for command: UInt16) -> UInt16 { command & 0x7FFF }

    /// Notifications have bit 15 set and are not answers to a read/write family.
    public var isNotification: Bool { command & 0xF000 == 0xE000 || command & 0xF000 == 0x6000 }

    public var description: String {
        String(format: "NTH ctrl=%02X cmd=%04X op=%d ", ctrl, command, opId) + payload.hexString
    }
}

/// Stream reassembler. Accepts frames with or without CRC (notifications often have none),
/// 16-bit lengths, and drops frames whose CRC does not match.
public struct NothingStreamParser: Sendable {
    private var buffer: [UInt8] = []
    public private(set) var crcErrors = 0

    public init() {}

    public mutating func feed(_ bytes: [UInt8]) -> [NothingFrame] {
        buffer.append(contentsOf: bytes)
        var frames: [NothingFrame] = []
        while buffer.count >= 8 {
            guard buffer[0] == NothingFrame.sync, buffer[2] == 0x01 else { buffer.removeFirst(); continue }
            let length = Int(buffer.uint16LE(at: 5)!)
            guard length <= NothingFrame.maxPayload else { buffer.removeFirst(); continue }
            let ctrl = buffer[1]
            let hasCRC = ctrl & NothingFrame.crcFlag != 0
            let total = 8 + length + (hasCRC ? 2 : 0)
            guard buffer.count >= total else { break }
            if hasCRC {
                let expected = CRC16Modbus.checksum(buffer[0..<(8 + length)])
                let got = buffer.uint16LE(at: 8 + length)!
                guard expected == got else { crcErrors += 1; buffer.removeFirst(); continue }
            }
            frames.append(NothingFrame(ctrl: ctrl, command: buffer.uint16LE(at: 3)!, opId: buffer[7],
                                       payload: Array(buffer[8..<(8 + length)])))
            buffer.removeFirst(total)
        }
        return frames
    }
}
