// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

final class PermissionJournalTests: XCTestCase {
    func testALineSaysWhenWhatAndWhatWasSeen() {
        let date = Date(timeIntervalSince1970: 0)
        let line = PermissionJournal.line(kind: .accessibility, state: .granted, at: date)
        XCTAssertTrue(line.hasPrefix("1970-01-01T00:00:00Z"), line)
        XCTAssertTrue(line.hasSuffix("accessibility granted"), line)
        XCTAssertEqual(line.split(separator: " ").count, 3)
        let asked = PermissionJournal.line(kind: .bluetooth, state: .notAsked, at: date)
        XCTAssertEqual(String(asked.split(separator: " ").last ?? ""), "notAsked")
    }

    func testOnlyAChangeIsWritten() {
        XCTAssertTrue(PermissionJournal.isChange(from: nil, to: .denied))
        XCTAssertFalse(PermissionJournal.isChange(from: .denied, to: .denied))
        XCTAssertTrue(PermissionJournal.isChange(from: .denied, to: .granted))
        XCTAssertTrue(PermissionJournal.isChange(from: .granted, to: .denied))
        XCTAssertFalse(PermissionJournal.isChange(from: .unreadable, to: .unreadable))
    }

    func testEveryStateHasItsWord() {
        let words = [PermissionState.granted, .denied, .notAsked, .unreadable].map(PermissionJournal.word)
        XCTAssertEqual(words, ["granted", "denied", "notAsked", "unreadable"])
        XCTAssertEqual(Set(words).count, 4)
    }
}
