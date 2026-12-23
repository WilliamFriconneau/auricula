// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

private final class Fake: @unchecked Sendable {
    var volume: Float? = 1
    var obeys = true
    var now: TimeInterval = 100
}

final class VolumeCapHoldingTests: XCTestCase {
    private func engine(_ fake: Fake) -> VolumeCapEngine {
        let engine = VolumeCapEngine(clock: { fake.now })
        engine.configure(.init(read: { fake.volume }, capScalar: { 0.5 },
                               write: { if fake.obeys { fake.volume = $0 } }))
        return engine
    }

    private func holding(_ engine: VolumeCapEngine) -> Bool {
        engine.queue.sync { engine.evaluate(); return engine.isHolding }
    }

    func testHoldsWhenTheWriteTakesEffect() {
        XCTAssertTrue(holding(engine(Fake())))
    }

    func testUnreadableVolumeDoesNotHold() {
        let fake = Fake()
        fake.volume = nil
        XCTAssertFalse(holding(engine(fake)))
    }

    func testIgnoredWritesDoNotHold() {
        let fake = Fake()
        fake.obeys = false
        let e = engine(fake)
        _ = holding(e)
        fake.now += 1.2
        XCTAssertFalse(holding(e))
        fake.obeys = true
        fake.now += 1.2
        XCTAssertTrue(holding(e))
    }
}
