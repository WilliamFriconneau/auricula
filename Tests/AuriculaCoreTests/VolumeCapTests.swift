// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

/// A fake output whose volume changes notify the engine, like Core Audio listeners do.
private final class FakeOutput: @unchecked Sendable {
    private let lock = NSLock()
    private var volume: Float
    /// Quantization step: written values are rounded UP to a multiple (a device that cannot hit the cap).
    var step: Float = 0
    /// A device that ignores writes completely.
    var ignoresWrites = false
    private(set) var writes = 0
    weak var engine: VolumeCapEngine?

    init(volume: Float) { self.volume = volume }

    var value: Float { lock.lock(); defer { lock.unlock() }; return volume }

    /// The user (or macOS) moves the volume.
    func userSets(_ v: Float) {
        lock.lock(); volume = v; lock.unlock()
        engine?.queue.async { [engine] in engine?.evaluate() }
    }

    func device(cap: Float) -> VolumeCapEngine.Device {
        .init(read: { [self] in value },
              capScalar: { cap },
              write: { [self] v in
                  lock.lock()
                  writes += 1
                  if !ignoresWrites { volume = step > 0 ? (v / step).rounded(.up) * step : v }
                  lock.unlock()
                  // The property listener fires after every write.
                  engine?.queue.async { [engine] in engine?.evaluate() }
              })
    }
}

final class VolumeCapTests: XCTestCase {
    private func drain(_ engine: VolumeCapEngine) {
        for _ in 0..<5 { engine.queue.sync {} }
    }

    func testLowersOnlyWhenAboveTheCapAndOnlyOnce() {
        let out = FakeOutput(volume: 0.9)
        let engine = VolumeCapEngine()
        out.engine = engine
        engine.configure(out.device(cap: 0.625))
        drain(engine)
        XCTAssertEqual(out.value, 0.625, accuracy: 0.0001)
        XCTAssertEqual(out.writes, 1)
    }

    func testUserCanLowerAndRaiseBelowTheCapWithoutAnyRewrite() {
        let out = FakeOutput(volume: 0.3)
        let engine = VolumeCapEngine()
        out.engine = engine
        engine.configure(out.device(cap: 0.625))
        for v: Float in [0.1, 0.5, 0.62, 0.2, 0.6] { out.userSets(v); drain(engine); XCTAssertEqual(out.value, v) }
        XCTAssertEqual(out.writes, 0)
    }

    func testRaisingAboveTheCapIsLoweredEachTimeButNeverLooped() {
        let out = FakeOutput(volume: 0.3)
        let engine = VolumeCapEngine()
        out.engine = engine
        engine.configure(out.device(cap: 0.625))
        for _ in 0..<3 { out.userSets(1.0); drain(engine); XCTAssertEqual(out.value, 0.625, accuracy: 0.0001) }
        XCTAssertEqual(out.writes, 3)
    }

    func testDeviceThatRoundsUpDoesNotStartAFight() {
        let out = FakeOutput(volume: 0.9)
        out.step = 0.0625 * 3 // 0.1875 steps: 0.625 becomes 0.75, above the cap forever
        let engine = VolumeCapEngine()
        out.engine = engine
        engine.configure(out.device(cap: 0.625))
        drain(engine)
        XCTAssertLessThanOrEqual(out.writes, 2)
    }

    func testDeviceThatIgnoresWritesIsNotHammered() {
        let out = FakeOutput(volume: 0.9)
        out.ignoresWrites = true
        let engine = VolumeCapEngine()
        out.engine = engine
        engine.configure(out.device(cap: 0.625))
        drain(engine)
        XCTAssertEqual(out.writes, 1)
        XCTAssertEqual(out.value, 0.9)
    }

    func testSafetyNetPausesAWriteStorm() {
        var g = VolumeCapGovernor()
        var written = 0
        // The reading keeps changing (another writer fights us) at 500 events per second.
        for i in 0..<500 {
            let current: Float = i % 2 == 0 ? 0.9 : 0.8
            if g.decide(current: current, cap: 0.5, now: Double(i) / 500) != nil { written += 1 }
        }
        XCTAssertLessThanOrEqual(written, VolumeCapGovernor.maxWritesPerSecond)
        XCTAssertEqual(g.trips, 1)
        // After the pause it works again.
        XCTAssertNotNil(g.decide(current: 0.95, cap: 0.5, now: 10))
    }

    /// The failure of 0.1.2: a stubborn device kept the main thread busy and the menu dead.
    /// With the cap on its own queue the main queue answers at once, even under a notification storm.
    func testMainQueueStaysResponsiveUnderAStormOfVolumeEvents() {
        let out = FakeOutput(volume: 0.9)
        out.ignoresWrites = true
        let engine = VolumeCapEngine()
        out.engine = engine
        engine.configure(out.device(cap: 0.625))
        let deadline = Date().addingTimeInterval(1.0)
        var worst: TimeInterval = 0
        while Date() < deadline {
            // 2000 events per second on the cap queue.
            for _ in 0..<50 { out.userSets(Bool.random() ? 0.9 : 0.95) }
            let start = Date()
            let answered = expectation(description: "main answers")
            DispatchQueue.main.async { answered.fulfill() }
            wait(for: [answered], timeout: 1)
            worst = max(worst, Date().timeIntervalSince(start))
            Thread.sleep(forTimeInterval: 0.02)
        }
        XCTAssertLessThan(worst, 0.1, "main queue answered in \(worst)s")
        drain(engine)
        XCTAssertLessThan(out.writes, 200)
    }

    func testHangDetector() {
        var d = HangDetector(limit: 8, now: 100)
        XCTAssertFalse(d.isHung(at: 105))
        XCTAssertTrue(d.isHung(at: 109))
        d.pong(at: 109)
        XCTAssertFalse(d.isHung(at: 110))
    }
}
