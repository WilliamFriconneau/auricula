// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import AuriculaCore

/// Two Macs, simulated by two stores sharing folders.
final class SyncTests: XCTestCase {
    private let key = DeviceKey(rawValue: "bt:a")
    private var root = URL(fileURLWithPath: NSTemporaryDirectory())
    private var cloud: SyncFolder { SyncFolder(folder: root) }

    override func setUp() {
        root = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func date(_ t: Double) -> Date { Date(timeIntervalSince1970: t) }

    private func mac(limit: Double = 80, at t: Double = 1) -> SettingsStore {
        var s = SettingsStore()
        s.noteSeen(key: key, name: "Phones", kind: .bluetooth, now: date(1))
        s.setHeadphone(key, true)
        s.setTarget(key, limit)
        s.outputs[0].modifiedAt = date(t)
        return s
    }

    private func change(_ s: inout SettingsStore, at t: Double, _ edit: (inout SettingsStore) -> Void) {
        let old = s
        edit(&s)
        s.stamp(since: old, now: date(t))
    }

    func testAStricterLimitCrossesAtOnce() throws {
        var a = mac()
        let b = mac()
        _ = try cloud.sync(a, includeAudiograms: false)
        change(&a, at: 5) { $0.setTarget(key, 70) }
        _ = try cloud.sync(a, includeAudiograms: false)
        let result = try cloud.sync(b, includeAudiograms: false)
        XCTAssertEqual(result.store.output(key)?.targetDB, 70)
        XCTAssertEqual(result.pending, [])
    }

    func testALooserLimitWaitsForAnAnswer() throws {
        var a = mac()
        let b = mac()
        change(&a, at: 5) { $0.setTarget(key, 90) }
        _ = try cloud.sync(a, includeAudiograms: false)
        var result = try cloud.sync(b, includeAudiograms: false)
        XCTAssertEqual(result.store.output(key)?.targetDB, 80)
        XCTAssertEqual(result.pending.count, 1)
        result.store.accept(result.pending[0])
        XCTAssertEqual(result.store.output(key)?.targetDB, 90)
    }

    /// General settings chosen before the sync existed carry no date: they still have to reach
    /// a Mac where nobody has touched them, in whichever order the two Macs sync.
    func testUndatedGeneralSettingsCross() throws {
        var a = SettingsStore()
        a.global.blockHeadsetMic = false
        a.global.scrollOnIcon = false
        a.global.defaultTargetDB = 75
        let b = SettingsStore()
        _ = try cloud.sync(b, includeAudiograms: false)
        _ = try cloud.sync(a, includeAudiograms: false)
        let onB = try cloud.sync(b, includeAudiograms: false)
        XCTAssertEqual(SharedSettings(onB.store.global), SharedSettings(a.global))
        XCTAssertEqual(onB.pending, [])
        let onA = try cloud.sync(a, includeAudiograms: false)
        XCTAssertEqual(SharedSettings(onA.store.global), SharedSettings(a.global))
    }

    func testALooserUndatedLimitIsAskedOnce() throws {
        var a = SettingsStore()
        a.global.defaultTargetDB = 90
        _ = try cloud.sync(a, includeAudiograms: false)
        let first = try cloud.sync(SettingsStore(), includeAudiograms: false)
        XCTAssertEqual(first.store.global.defaultTargetDB, 80)
        XCTAssertEqual(first.pending, [.sharedLimit(90)])
        XCTAssertEqual(try cloud.sync(first.store, includeAudiograms: false).pending, [])
    }

    func testADatedReturnToDefaultsBeatsUndatedSettings() throws {
        var a = SettingsStore()
        a.global.scrollOnIcon = false
        var b = SettingsStore()
        change(&b, at: 5) { $0.global.scrollOnIcon = false }
        change(&b, at: 6) { $0.global.scrollOnIcon = true }
        _ = try cloud.sync(b, includeAudiograms: false)
        XCTAssertTrue(try cloud.sync(a, includeAudiograms: false).store.global.scrollOnIcon)
    }

    func testRemovalDoesNotComeBack() throws {
        var a = mac()
        a.setLimiter(key, false)
        let b = a
        _ = try cloud.sync(a, includeAudiograms: false)
        change(&a, at: 5) { $0.forget(key) }
        _ = try cloud.sync(a, includeAudiograms: false)
        let result = try cloud.sync(b, includeAudiograms: false)
        XCTAssertNil(result.store.output(key))
        XCTAssertNil(try cloud.sync(a, includeAudiograms: false).store.output(key))
    }

    func testRemovingALimitedHeadphoneElsewhereIsAsked() throws {
        var a = mac()
        change(&a, at: 5) { $0.forget(key) }
        _ = try cloud.sync(a, includeAudiograms: false)
        let result = try cloud.sync(mac(), includeAudiograms: false)
        XCTAssertNotNil(result.store.output(key))
        XCTAssertEqual(result.pending, [.removal(key, date(5))])
    }

    func testAudiogramsOnlyWithTheSwitchAndAddUp() throws {
        var a = mac()
        _ = a.recordThresholds(key, [500: -90, 1000: -90, 2000: -90], now: date(2))
        _ = try cloud.sync(a, includeAudiograms: false)
        XCTAssertFalse(try String(contentsOf: cloud.file, encoding: .utf8).contains("audiograms"))
        _ = try cloud.sync(a, includeAudiograms: true)
        var b = mac()
        _ = b.recordThresholds(key, [500: -80, 1000: -80, 2000: -80], now: date(3))
        XCTAssertEqual(try cloud.sync(b, includeAudiograms: true).store.output(key)?.audiograms?.count, 2)
    }

    func testDamagedFileKeepsTheLocalSettings() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: cloud.file)
        let a = mac()
        XCTAssertEqual(try cloud.sync(a, includeAudiograms: false).store, a)
        XCTAssertEqual(try Data(contentsOf: cloud.damaged), Data("not json".utf8))
    }

    func testNewerVersionIsLeftAlone() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("{\"version\":99}".utf8).write(to: cloud.file)
        XCTAssertThrowsError(try cloud.sync(mac(), includeAudiograms: false))
        XCTAssertEqual(try Data(contentsOf: cloud.file), Data("{\"version\":99}".utf8))
    }

    func testSameNameUnderAnotherIdentifierIsAsked() {
        var s = mac()
        let other = DeviceKey(rawValue: "uid:x")
        s.noteSeen(key: other, name: "Phones", kind: .bluetooth)
        XCTAssertEqual(s.sameHeadphoneCandidate(for: other)?.key, key)
        s.adopt(key, for: other)
        XCTAssertEqual(s.output(other)?.isHeadphone, true)
    }

    func testAnotherHeadphoneAnswerIsKeptAndCrosses() throws {
        var a = mac()
        let other = DeviceKey(rawValue: "uid:x")
        a.noteSeen(key: other, name: "Phones", kind: .bluetooth)
        var b = a
        a.rejectSameHeadphone(for: other)
        XCTAssertNil(a.sameHeadphoneCandidate(for: other))
        a = SettingsStore.decoded(from: try a.encoded())
        XCTAssertNil(a.sameHeadphoneCandidate(for: other))
        _ = try cloud.sync(a, includeAudiograms: false)
        b = try cloud.sync(b, includeAudiograms: false).store
        XCTAssertEqual(b.differentHeadphones, [other])
        a.forget(other)
        XCTAssertEqual(a.differentHeadphones, [])
    }

    func testAMacThatOnlySawTheHeadphoneTakesItsSettings() throws {
        var a = mac(limit: 70)
        a.outputs[0].modifiedAt = nil
        var b = SettingsStore()
        let empty = b
        b.noteSeen(key: key, name: "Phones", kind: .bluetooth, now: date(9))
        b.stamp(since: empty, now: date(9))
        XCTAssertNil(b.output(key)?.modifiedAt)
        _ = try cloud.sync(a, includeAudiograms: false)
        XCTAssertEqual(try cloud.sync(b, includeAudiograms: false).store.output(key)?.targetDB, 70)
    }

    func testNothingIsRewrittenForANameOrALastSeenDate() throws {
        let a = mac()
        var b = mac()
        b.outputs[0].name = "Other name"
        b.outputs[0].lastSeen = date(50)
        _ = try cloud.sync(a, includeAudiograms: false)
        let before = try Data(contentsOf: cloud.file)
        _ = try cloud.sync(b, includeAudiograms: false)
        XCTAssertEqual(try Data(contentsOf: cloud.file), before)
    }

    func testRestoreBringsBackTheValuesBeforeTheLastWrite() throws {
        var a = mac(limit: 70)
        _ = try cloud.sync(a, includeAudiograms: false)
        change(&a, at: 5) { $0.setTarget(key, 90) }
        _ = try cloud.sync(a, includeAudiograms: false)
        let previous = try XCTUnwrap(cloud.previousDocument())
        XCTAssertEqual(a.restoring(previous).output(key)?.targetDB, 70)
    }

    func testNoICloudDriveMeansNoFolder() throws {
        XCTAssertNil(SyncFolder.iCloudDrive(home: root))
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs"),
            withIntermediateDirectories: true)
        XCTAssertEqual(SyncFolder.iCloudDrive(home: root)?.folder.lastPathComponent, "Auricula")
    }

    private func tested() -> SettingsStore {
        var s = mac()
        s.outputs[0].audiograms = [Audiogram(date: date(2), gains: [1000: 0.01])]
        return s
    }

    private func sent() throws -> [Audiogram]? {
        try JSONDecoder().decode(SyncDocument.self, from: Data(contentsOf: cloud.file)).outputs[0].audiograms
    }

    func testNothingIsSentBeforeTheAnswer() throws {
        let choice = SyncChoice(answered: false, levelTests: nil)
        XCTAssertNil(try cloud.sync(tested(), choice: choice))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
    }

    func testLevelTestsAreSentAfterContinueWithTheSwitchLeftOn() throws {
        _ = try cloud.sync(tested(), choice: SyncChoice(answered: true, levelTests: nil))
        XCTAssertEqual(try sent()?.count, 1)
        let other = try cloud.sync(mac(), choice: SyncChoice(answered: true, levelTests: nil))
        XCTAssertEqual(other?.store.output(key)?.audiograms?.count, 1)
    }

    func testSwitchedOffTheRestIsSyncedWithoutTheLevelTests() throws {
        let off = SyncChoice(answered: true, levelTests: false)
        var a = tested()
        change(&a, at: 5) { $0.setTarget(key, 70) }
        _ = try cloud.sync(a, choice: off)
        XCTAssertNil(try sent())
        XCTAssertEqual(try cloud.sync(mac(), choice: off)?.store.output(key)?.targetDB, 70)
    }

    func testAMacSwitchedOffLeavesTheOthersLevelTests() throws {
        _ = try cloud.sync(tested(), choice: SyncChoice(answered: true, levelTests: true))
        var b = mac()
        change(&b, at: 9) { $0.setTarget(key, 60) }
        _ = try cloud.sync(b, choice: SyncChoice(answered: true, levelTests: false))
        XCTAssertEqual(try sent()?.count, 1)
    }
}
