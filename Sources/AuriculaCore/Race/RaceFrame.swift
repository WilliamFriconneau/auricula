// SPDX-License-Identifier: GPL-3.0-or-later
//
// Airoha RACE framing. Facts from the community protocol notes of the MIT-licensed
// airreps-studio project (see NOTICE.md); this is an independent implementation.
//
// Frame: [0]=0x05 | [1]=type | [2..3]=length u16 LE (= 2 + payload) | [4..5]=command u16 LE | [6..]=payload
import Foundation

public enum RaceType: UInt8, CaseIterable, Sendable {
    case request = 0x5A
    case response = 0x5B
    case commandNoResponse = 0x5C
    case indication = 0x5D
}

public struct RaceFrame: Equatable, Sendable, CustomStringConvertible {
    /// Only the normal channel header is supported. The FOTA header (0x15) is
    /// deliberately not modelled: Auricula never updates firmware.
    public static let header: UInt8 = 0x05
    public static let maxLength = 4096

    public var type: RaceType
    public var command: UInt16
    public var payload: [UInt8]

    public init(type: RaceType, command: UInt16, payload: [UInt8] = []) {
        self.type = type
        self.command = command
        self.payload = payload
    }

    public static func request(_ command: UInt16, _ payload: [UInt8] = []) -> RaceFrame {
        RaceFrame(type: .request, command: command, payload: payload)
    }

    public func encoded() -> [UInt8] {
        let length = UInt16(2 + payload.count)
        return [RaceFrame.header, type.rawValue] + [UInt8](uint16LE: length) + [UInt8](uint16LE: command) + payload
    }

    public var description: String {
        String(format: "RACE %02X cmd=%04X ", type.rawValue, command) + payload.hexString
    }
}

/// Stream reassembler. Resynchronises byte by byte on a bad header, bad type or a
/// length outside [2, 4096].
public struct RaceStreamParser: Sendable {
    private var buffer: [UInt8] = []

    public init() {}

    public var pendingByteCount: Int { buffer.count }

    public mutating func feed(_ bytes: [UInt8]) -> [RaceFrame] {
        buffer.append(contentsOf: bytes)
        var frames: [RaceFrame] = []
        while buffer.count >= 4 {
            guard buffer[0] == RaceFrame.header, let type = RaceType(rawValue: buffer[1]) else {
                buffer.removeFirst()
                continue
            }
            let length = Int(buffer.uint16LE(at: 2)!)
            guard length >= 2, length <= RaceFrame.maxLength else {
                buffer.removeFirst()
                continue
            }
            let total = 4 + length
            guard buffer.count >= total else { break }
            let command = buffer.uint16LE(at: 4)!
            let payload = Array(buffer[6..<total])
            frames.append(RaceFrame(type: type, command: command, payload: payload))
            buffer.removeFirst(total)
        }
        return frames
    }
}
