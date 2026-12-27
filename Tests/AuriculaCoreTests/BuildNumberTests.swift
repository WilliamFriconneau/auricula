// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import XCTest
@testable import AuriculaCore

/// The build number rule of 26 December 2026: one number per published version, never reused, and
/// the file `Resources/build-history.txt` is the place that decides. 0.2.8 and 0.2.9 both went out
/// as build 12 before the rule, and nothing could tell their binaries apart.
final class BuildNumberTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private var history: String {
        get throws {
            try String(contentsOf: root.appendingPathComponent("Resources/build-history.txt"), encoding: .utf8)
        }
    }

    /// The version and the build number the app really carries.
    private var versionAndBuild: (version: String, build: Int) {
        get throws {
            let path = root.appendingPathComponent("Resources/Info.plist")
            let data = try Data(contentsOf: path)
            let plist = try XCTUnwrap(
                try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                "Resources/Info.plist is not a dictionary")
            let version = try XCTUnwrap(plist["CFBundleShortVersionString"] as? String)
            let build = try XCTUnwrap(Int(try XCTUnwrap(plist["CFBundleVersion"] as? String)))
            return (version, build)
        }
    }

    func testTheRepositoryHistoryAcceptsTheAppItCarries() throws {
        let (version, build) = try versionAndBuild
        XCTAssertEqual(BuildHistory.problems(try history, version: version, build: build), [])
    }

    func testTheHistoryReadsTheNumbersItRecords() throws {
        let entries = BuildHistory.entries(try history)
        XCTAssertEqual(entries.first, BuildHistory.Entry(version: "0.2.8", build: 12, current: false))
        XCTAssertEqual(entries.last, BuildHistory.Entry(version: "0.2.13", build: 18, current: true))
    }

    func testTwoVersionsCannotShareABuildNumber() {
        let text = """
        0.2.10 13 courant
        0.2.11 13 courant
        """
        let problems = BuildHistory.problems(text, version: "0.2.11", build: 13)
        XCTAssertTrue(problems.contains { $0.contains("même numéro") }, "\(problems)")
    }

    func testABuildNumberMustRise() {
        let text = """
        0.2.10 14 courant
        0.2.11 13 courant
        """
        let problems = BuildHistory.problems(text, version: "0.2.11", build: 13)
        XCTAssertTrue(problems.contains { $0.contains("ne monte pas") }, "\(problems)")
    }

    func testABuildNumberFromBeforeTheRuleCannotComeBack() {
        let text = """
        0.2.8 12 ancien
        0.2.9 12 ancien
        0.2.10 12 courant
        """
        let problems = BuildHistory.problems(text, version: "0.2.10", build: 12)
        XCTAssertTrue(problems.contains { $0.contains("déjà utilisé avant la règle") }, "\(problems)")
    }

    func testAVersionThatWasNotRecordedIsRefused() throws {
        let (version, build) = try versionAndBuild
        // The file as it is, asked about the next version: the last line no longer matches.
        let problems = BuildHistory.problems(try history, version: version + "-next", build: build + 1)
        XCTAssertTrue(problems.contains { $0.contains("dernière ligne") }, "\(problems)")
    }

    func testAnEmptyHistoryIsRefused() {
        let problems = BuildHistory.problems("# rien\n", version: "0.2.10", build: 13)
        XCTAssertEqual(problems, ["build-history: aucune version lisible"])
    }
}
