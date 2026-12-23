// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

/// Answers each request with the next scripted chunk of bytes.
private final class Script: ByteTransport {
    var onBytes: (([UInt8]) -> Void)?
    var answers: [[UInt8]] = []
    var sent: [[UInt8]] = []
    func send(_ bytes: [UInt8]) throws {
        sent.append(bytes)
        if !answers.isEmpty { onBytes?(answers.removeFirst()) }
    }
}

final class TruncatedFrameTests: XCTestCase {
    private func answer(_ payload: [UInt8]) -> [UInt8] {
        RaceFrame(type: .response, command: RaceCommand.vendor, payload: payload).encoded()
    }

    func testATruncatedAnswerDoesNotSwallowTheNextOne() async throws {
        let script = Script()
        let good = answer([0x0A, 1, 0, 0, 1])
        script.answers = [Array(good.dropLast(3)), good]
        let client = RaceClient(transport: script)
        do { _ = try await client.transact(YFY.readSettingsRequest(), timeout: 0.05); XCTFail("truncated") } catch {}
        let frame = try await client.transact(YFY.readSettingsRequest(), timeout: 0.5)
        XCTAssertEqual(frame.payload, [0x0A, 1, 0, 0, 1])
    }

    func testRandomAndCutBytesNeverCrash() {
        var race = RaceStreamParser(), nothing = NothingStreamParser()
        var seed: UInt64 = 1
        for _ in 0..<3000 {
            let chunk: [UInt8] = (0..<Int(seed % 40)).map { _ in
                seed = seed &* 6364136223846793005 &+ 1
                let byte = UInt8(truncatingIfNeeded: seed >> 33)
                return byte < 40 ? [0x05, 0x55, 0x5B, 0x01][Int(byte) % 4] : byte
            }
            seed = seed &* 6364136223846793005 &+ 1
            for f in race.feed(chunk) {
                _ = CheckDeviceInfo(payload: f.payload)
                _ = YFYSettingsSnapshot(payload: f.payload)
                _ = YFY.partner(fromQuery: f)
                _ = YFY.nvkeyData(f)
                _ = YFY.relayedResponse(f)
            }
            for f in nothing.feed(chunk) {
                _ = NothingDecode.battery(f.payload)
                _ = NothingDecode.anc(f.payload, previous: nil)
            }
        }
    }

    func testLegacyWriteNeedsTwoIdenticalReads() async throws {
        let script = Script()
        // Known model 0x91 without the new-protocol flag.
        let check = answer([0x09, 0x91, 0x0C, 0, 0, 0x62, 1, 0])
        script.answers = [check, answer([0x0A, 1, 0, 0, 1]), [], [], answer([0x0A, 1, 0, 0, 2])]
        let device = RaceDevice(transport: script)
        try await device.readAll()
        do { try await device.write(.earDetection, value: 0); XCTFail("reads differ") } catch {}
        let writes = script.sent.filter { $0.count > 6 && ($0[6] == 0x0B || $0[6] == 0x0F) && $0[4] == 0x00 && $0[5] == 0x21 }
        XCTAssertTrue(writes.isEmpty)
    }
}
