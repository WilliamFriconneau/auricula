// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
@testable import AuriculaCore

/// In-memory emulation of a YFY/Airoha device. Answers synchronously on a background queue.
final class FakeRaceDevice: ByteTransport {
    var onBytes: (([UInt8]) -> Void)?
    var projectId: UInt8
    var flags1: UInt8
    var settings: [UInt8]
    var name = "Placeholder Buds"
    var partnerName = "Placeholder Buds"
    private(set) var received: [RaceFrame] = []
    private var parser = RaceStreamParser()
    private let queue = DispatchQueue(label: "fake.race")

    init(projectId: UInt8, flags1: UInt8 = 0x80 | 0x04 | 0x08) {
        self.projectId = projectId
        self.flags1 = flags1
        var s = [UInt8](repeating: 0xFF, count: 38)
        s[0] = 0x0A
        s[1] = 1      // ear detection
        s[3] = 0      // popup (validity byte)
        s[4] = 1; s[5] = 2
        s[8] = 1      // scene
        s[9] = 2      // ANC on
        s[10] = 0x30  // EQ preset 0 of 3
        s[11] = 0     // game mode
        settings = s
    }

    var sentWrites: [RaceFrame] { received.filter(RaceCommandPolicy.isWrite) }

    func send(_ bytes: [UInt8]) throws {
        for frame in parser.feed(bytes) {
            received.append(frame)
            if let answers = answer(frame) {
                queue.async { for a in answers { self.onBytes?(a.encoded()) } }
            }
        }
    }

    private func answer(_ f: RaceFrame) -> [RaceFrame]? {
        func resp(_ cmd: UInt16, _ p: [UInt8]) -> RaceFrame { RaceFrame(type: .response, command: cmd, payload: p) }
        switch f.command {
        case RaceCommand.vendor:
            switch f.payload.first {
            case 0x09:
                return [resp(f.command, [0x09, projectId, flags1, 0, 0, 0x62, 1, 0, 0, 0x50, 0xD5, 0x40, 0x05])]
            case 0x0A:
                return [resp(f.command, settings)]
            case 0x0F:
                let id = Int(f.payload[1])
                settings[id] = f.payload[4]
                return [resp(f.command, [0x0F, f.payload[1], 0x00, 0x00, 0x00])]
            default: return nil
            }
        case RaceCommand.nvkeyRead:
            let key = f.payload.uint16LE(at: 0)!
            let data: [UInt8] = key == NVKey.firmwareVersion ? Array("1.0.0".utf8) : Array(name.utf8)
            return [resp(f.command, [UInt8](uint16LE: UInt16(data.count)) + data)]
        case RaceCommand.nvkeyWrite:
            name = String(decoding: f.payload.dropFirst(2), as: UTF8.self)
            return [resp(f.command, [0x00])]
        case RaceCommand.partnerQuery:
            return [resp(f.command, [0x04, 0x01, 0x05, 0x06])]
        case RaceCommand.partnerRelay:
            guard let inner = RaceCommandPolicy.innerFrame(ofRelay: f) else { return [resp(f.command, [0x01])] }
            var innerAnswer: RaceFrame
            if inner.command == RaceCommand.nvkeyWrite {
                partnerName = String(decoding: inner.payload.dropFirst(2), as: UTF8.self)
                innerAnswer = resp(inner.command, [0x00])
            } else {
                let data = Array(partnerName.utf8)
                innerAnswer = resp(inner.command, [UInt8](uint16LE: UInt16(data.count)) + data)
            }
            return [resp(f.command, [0x00]),
                    RaceFrame(type: .indication, command: f.command, payload: [f.payload[0], f.payload[1]] + innerAnswer.encoded())]
        default:
            return nil
        }
    }
}

/// In-memory emulation of a Nothing/CMF device.
final class FakeNothingDevice: ByteTransport {
    var onBytes: (([UInt8]) -> Void)?
    private(set) var received: [NothingFrame] = []
    private var parser = NothingStreamParser()
    private let queue = DispatchQueue(label: "fake.nothing")
    var anc: UInt8 = 5
    var eq: UInt8 = 0
    var lowLatency = false
    /// Answers the write but keeps its old value.
    var ignoresWrites = false

    func send(_ bytes: [UInt8]) throws {
        for f in parser.feed(bytes) {
            received.append(f)
            let p: [UInt8]?
            switch f.command {
            case NothingCommand.readFirmware: p = Array("1.0.1.101".utf8)
            case NothingCommand.readBattery: p = [3, 2, 0x50, 3, 0xD5, 4, 0x40]
            case NothingCommand.readANC: p = [1, anc, 0]
            case NothingCommand.writeANC: anc = f.payload[1]; p = []
            case NothingCommand.readEQ: p = [eq, 0]
            case NothingCommand.writeEQ: if !ignoresWrites { eq = f.payload[0] }; p = []
            case NothingCommand.readLowLatency: p = [lowLatency ? 1 : 0]
            case NothingCommand.writeLowLatency: lowLatency = f.payload[0] == 1; p = []
            case NothingCommand.readInEar: p = [1, 1, 1]
            default: p = nil
            }
            if let p {
                let r = NothingFrame(ctrl: 0x60, command: NothingFrame.responseCommand(for: f.command), opId: f.opId, payload: p)
                queue.async { self.onBytes?(r.encoded()) }
            }
        }
    }

    var writes: [NothingFrame] { received.filter { NothingCommand.isWrite($0.command) } }
}
