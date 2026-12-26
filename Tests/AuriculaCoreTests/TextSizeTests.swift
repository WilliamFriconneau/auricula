// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import XCTest
@testable import AuriculaCore

/// Every window follows the text size the person chose on the Mac, so no view may pin a font size
/// in points: a pinned size ignores that setting, and the window then reads the same at every size.
///
/// Two kinds of line are allowed, and must say why on the line itself with the words "not text":
/// a symbol drawn inside a fixed circle, for instance, is a glyph whose box does not grow.
final class TextSizeTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// Everything that fixes a point size instead of asking the system for its own.
    private let pinned = [
        ".font(.system(size:",
        "Font.system(",
        "NSFont.systemFont(ofSize:",
        ".font(.custom(",
        "NSFont(name:",
    ]

    private func sources() throws -> [URL] {
        let base = root.appendingPathComponent("Sources")
        guard let walk = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else {
            return []
        }
        return walk.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    func testNoViewPinsAFontSize() throws {
        var offenders: [String] = []
        for file in try sources() {
            let text = try String(contentsOf: file, encoding: .utf8)
            let name = file.path.replacingOccurrences(of: root.path + "/", with: "")
            for (index, line) in text.components(separatedBy: .newlines).enumerated() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") || trimmed.hasPrefix("///") { continue }
                if line.contains("not text") { continue }
                guard pinned.contains(where: { line.contains($0) }) else { continue }
                offenders.append("\(name):\(index + 1) \(trimmed)")
            }
        }
        XCTAssertEqual(offenders, [], "a fixed font size ignores the text size of the system:\n"
                       + offenders.joined(separator: "\n"))
    }

    /// A render must be able to ask for a bigger text size, otherwise nothing proves that the
    /// windows follow the setting: the proof is two renders of the same view, two fingerprints.
    func testEveryRendererAcceptsATextSize() throws {
        let file = root.appendingPathComponent("Sources/AuriculaApp/PaneRenderer.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        for entry in ["func render(", "func renderThresholdSheet(", "func renderLevels(", "func renderPanel("] {
            let block = text.components(separatedBy: entry).dropFirst().first ?? ""
            let signature = block.prefix(while: { $0 != "{" })
            XCTAssertTrue(signature.contains("textSize: DynamicTypeSize"),
                          "\(entry) does not take a text size, so no render can prove the difference")
        }
        XCTAssertTrue(text.contains(".environment(\\.dynamicTypeSize, textSize)"),
                      "the text size is never given to the hosting view")
    }
}
