// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

/// The two promises of the quick level test: it waits for silence instead of playing over
/// someone's music, and it writes frequencies the way a French reader expects them.
final class TestToneTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    func testToneWaitsWhileAnotherSoundPlays() {
        var gate = TestToneGate()
        XCTAssertFalse(gate.mayPlay(otherSoundPlaying: true, now: t0))
        XCTAssertFalse(gate.mayPlay(otherSoundPlaying: true, now: t0.addingTimeInterval(30)),
                       "a playing sound holds the beep back, however long")
    }

    func testToneOpensAfterTheQuietPeriod() {
        var gate = TestToneGate()
        XCTAssertFalse(gate.mayPlay(otherSoundPlaying: false, now: t0),
                       "the first call starts the count, it does not open at once")
        XCTAssertFalse(gate.mayPlay(otherSoundPlaying: false, now: t0.addingTimeInterval(1)))
        XCTAssertTrue(gate.mayPlay(otherSoundPlaying: false, now: t0.addingTimeInterval(TestToneGate.quietPeriod)))
    }

    func testUnknownAnswerLetsTheToneThrough() {
        var gate = TestToneGate()
        XCTAssertTrue(gate.mayPlay(otherSoundPlaying: nil, now: t0),
                      "macOS says nothing: a beep of our own bothers nobody")
    }

    func testQuietCountRestartsWhenASoundComesBack() {
        var gate = TestToneGate()
        XCTAssertFalse(gate.mayPlay(otherSoundPlaying: false, now: t0))
        XCTAssertFalse(gate.mayPlay(otherSoundPlaying: false, now: t0.addingTimeInterval(1.5)))
        XCTAssertFalse(gate.mayPlay(otherSoundPlaying: true, now: t0.addingTimeInterval(2)))
        XCTAssertFalse(gate.mayPlay(otherSoundPlaying: false, now: t0.addingTimeInterval(3)),
                       "the silence starts from zero again after the other sound")
        XCTAssertTrue(gate.mayPlay(otherSoundPlaying: false,
                                   now: t0.addingTimeInterval(3 + TestToneGate.quietPeriod)))
    }

    func testFrequencyTakesTheThousandsSeparator() {
        // A no-break space, not the thin one: the capture showed a thin space reading as none.
        // French interface: a no-break space. English: a comma, the same number.
        XCTAssertEqual(ThresholdCalibration.frequencyLabel(1000, thousandsSeparator: "\u{00A0}"), "1\u{00A0}000")
        XCTAssertEqual(ThresholdCalibration.frequencyLabel(2000, thousandsSeparator: "\u{00A0}"), "2\u{00A0}000")
        XCTAssertEqual(ThresholdCalibration.frequencyLabel(8000, thousandsSeparator: "\u{00A0}"), "8\u{00A0}000")
        XCTAssertEqual(ThresholdCalibration.frequencyLabel(1000, thousandsSeparator: ","), "1,000")
        XCTAssertEqual(ThresholdCalibration.frequencyLabel(250, thousandsSeparator: ","), "250")
        XCTAssertEqual(ThresholdCalibration.frequencyLabel(500, thousandsSeparator: "\u{00A0}"), "500")
    }
}
