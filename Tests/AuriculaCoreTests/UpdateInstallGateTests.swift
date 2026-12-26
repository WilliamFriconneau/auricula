// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import XCTest
@testable import AuriculaCore

final class UpdateInstallGateTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    func testInstallsOnlyAfterAQuietMinute() {
        var gate = UpdateInstallGate()
        XCTAssertFalse(gate.mayInstall(soundPlaying: false, microphoneInUse: false, now: start))
        XCTAssertFalse(gate.mayInstall(soundPlaying: false, microphoneInUse: false, now: start + 59))
        XCTAssertTrue(gate.mayInstall(soundPlaying: false, microphoneInUse: false, now: start + 60))
    }

    func testSoundOrCallStartsTheMinuteAgain() {
        for (sound, mic) in [(true, false), (false, true)] {
            var gate = UpdateInstallGate()
            _ = gate.mayInstall(soundPlaying: false, microphoneInUse: false, now: start)
            XCTAssertFalse(gate.mayInstall(soundPlaying: sound, microphoneInUse: mic, now: start + 60))
            XCTAssertFalse(gate.mayInstall(soundPlaying: false, microphoneInUse: false, now: start + 70))
            XCTAssertTrue(gate.mayInstall(soundPlaying: false, microphoneInUse: false, now: start + 130))
        }
    }

    func testAnUnknownStateNeverInstalls() {
        var gate = UpdateInstallGate()
        for t in [0.0, 120, 600] {
            XCTAssertFalse(gate.mayInstall(soundPlaying: nil, microphoneInUse: false, now: start + t))
            XCTAssertFalse(gate.mayInstall(soundPlaying: false, microphoneInUse: nil, now: start + t))
        }
    }

    func testNoUpdatesWithoutFeedAndKey() {
        let key = Data(repeating: 1, count: 32).base64EncodedString()
        XCTAssertTrue(UpdateConfiguration.isUsable(feedURL: "https://example.org/appcast.xml", publicKey: key))
        XCTAssertFalse(UpdateConfiguration.isUsable(feedURL: nil, publicKey: key))
        XCTAssertFalse(UpdateConfiguration.isUsable(feedURL: "http://example.org/appcast.xml", publicKey: key))
        XCTAssertFalse(UpdateConfiguration.isUsable(feedURL: "https://example.org/appcast.xml", publicKey: nil))
        XCTAssertFalse(UpdateConfiguration.isUsable(feedURL: "https://example.org/appcast.xml", publicKey: "abc"))
    }

    /// The app as shipped carries neither a feed nor a public key, so the updater never starts:
    /// no Updates section and no network call.
    func testTheShippedInfoPlistKeepsUpdatesOff() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Resources/Info.plist"))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let feed = plist["SUFeedURL"] as? String
        let key = plist["SUPublicEDKey"] as? String
        XCTAssertNil(feed)
        XCTAssertNil(key)
        XCTAssertFalse(UpdateConfiguration.isUsable(feedURL: feed, publicKey: key))
    }
}
