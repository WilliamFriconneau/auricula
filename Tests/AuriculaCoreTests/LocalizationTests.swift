// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import XCTest
@testable import AuriculaCore

/// Checks that every visible string has a French translation, using the source files
/// and the translation files of the repository.
final class LocalizationTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func strings(_ relative: String) throws -> [String: String] {
        let data = try Data(contentsOf: root.appendingPathComponent(relative))
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try XCTUnwrap(plist as? [String: String], relative)
    }

    private let languages = ["en", "fr"]
    private func table(_ lang: String) throws -> [String: String] {
        try strings("Sources/AuriculaApp/Resources/\(lang).lproj/Localizable.strings")
    }

    /// Keys with at least one letter outside placeholders, or a percent sign (spaced differently
    /// from one language to the other), need a translation.
    private func needsTranslation(_ key: String) -> Bool {
        let stripped = key.replacingOccurrences(of: #"%(\d+\$)?@"#, with: "", options: .regularExpression)
        return stripped.rangeOfCharacter(from: .letters) != nil || key.contains("%%")
    }

    /// User-visible literals found in the sources.
    private func keysInSources() throws -> Set<String> {
        let literal = #""((?:[^"\\]|\\.)*)""#
        let patterns = [
            #"Loc\.t\(\s*"# + literal,
            #"(?:refused|UserMessage|failed|capabilityMissing)\(\s*"# + literal,
            #"readOnlyReason:\s*"# + literal,
            #"\?\?\s*"# + literal + #"\s*\)"#,
            #"return\s+"# + literal + #"\s*(?=\n|\})"#,
            #"\(\s*\d+\s*,\s*"# + literal + #"\s*\)"#,
        ].map { try! NSRegularExpression(pattern: $0) }
        var keys = Set<String>()
        let sources = root.appendingPathComponent("Sources")
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)!
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            let range = NSRange(text.startIndex..., in: text)
            for p in patterns {
                for m in p.matches(in: text, range: range) {
                    guard let r = Range(m.range(at: 1), in: text) else { continue }
                    let key = String(text[r]).replacingOccurrences(of: #"\""#, with: "\"")
                    if needsTranslation(key) && !key.contains("\\(") { keys.insert(key) }
                }
            }
        }
        return keys
    }

    /// Labels coming from the protocol layer.
    private func keysFromCore() -> Set<String> {
        var keys = Set<String>()
        for s in YFYSetting.allCases {
            keys.insert(s.label)
            s.options.forEach { keys.insert($0.1) }
        }
        NothingANCMode.allCases.forEach { keys.insert($0.label) }
        for p: UInt8 in [0x00, 0x91, 0x92, 0xAF] { RaceModelCatalog.sceneLabels(projectId: p).forEach { keys.insert($0) } }
        for family in [NothingEQFamily.nothing, .cmf] {
            let model = NothingModel(base: "B000", name: "-", ancLevel: 0, hasInEar: false, eqFamily: family)
            model.eqPresets.forEach { keys.insert($0.1) }
        }
        let errors: [UserFacingError] = [
            TransportError.timeout, TransportError.notConnected, TransportError.unexpectedAnswer,
            RaceGuardError.noCheckDevice, RaceGuardError.noValidSettingsRead,
            RaceGuardError.unknownModel(projectId: 1), RaceGuardError.unsupportedSetting(1),
            RaceGuardError.capabilityMissing("The device does not report Game Mode."), RaceGuardError.valueOutOfRange,
            RaceGuardError.nameNotRead, RaceGuardError.invalidName,
            RacePolicyError.commandNotAllowed(1), RacePolicyError.subcommandNotAllowed(1),
            RacePolicyError.nvkeyNotWritable(1), RacePolicyError.malformed,
            NothingGuardError.unknownModel, NothingGuardError.commandNotAllowed(1),
            NothingGuardError.readRequired(1), NothingGuardError.unsupported,
        ]
        errors.forEach { keys.insert($0.message.format) }
        return keys.filter(needsTranslation)
    }

    func testNoFrenchKeyIsMissing() throws {
        let en = try table("en"), fr = try table("fr")
        let used = try keysInSources().union(keysFromCore())
        XCTAssertGreaterThan(used.count, 100, "the source scan found too few strings")
        let missingFR = used.subtracting(fr.keys).sorted()
        let missingEN = used.subtracting(en.keys).sorted()
        XCTAssertEqual(missingFR, [], "missing in fr.lproj")
        XCTAssertEqual(missingEN, [], "missing in en.lproj")
        XCTAssertEqual(Set(en.keys).subtracting(fr.keys).sorted(), [], "in en.lproj but not in fr.lproj")
        XCTAssertEqual(Set(fr.keys).subtracting(en.keys).sorted(), [], "in fr.lproj but not in en.lproj")
        XCTAssertEqual(Set(fr.keys).subtracting(used).sorted(), [], "unused keys")
    }

    func testTranslationsKeepPlaceholdersAndAreNotEmpty() throws {
        let en = try table("en"), fr = try table("fr")
        for (key, value) in en {
            XCTAssertEqual(value, key, "English value must equal its key")
            let french = try XCTUnwrap(fr[key], "no French text for: \(key)")
            XCTAssertFalse(french.trimmingCharacters(in: .whitespaces).isEmpty, key)
            XCTAssertEqual(UserMessage.placeholderCount(french), UserMessage.placeholderCount(key), key)
        }
    }

    func testInfoPlistUsageDescriptionsAreLocalized() throws {
        let data = try Data(contentsOf: root.appendingPathComponent("Resources/Info.plist"))
        let info = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let usageKeys = Set(info.keys.filter { $0.hasSuffix("UsageDescription") })
        XCTAssertTrue(usageKeys.contains("NSAudioCaptureUsageDescription"))
        for lang in languages {
            let t = try strings("Resources/\(lang).lproj/InfoPlist.strings")
            XCTAssertEqual(Set(t.keys).intersection(usageKeys), usageKeys, lang)
            for k in usageKeys { XCTAssertFalse(t[k, default: ""].isEmpty, "\(lang) \(k)") }
        }
        let fr = try strings("Resources/fr.lproj/InfoPlist.strings")
        let en = try strings("Resources/en.lproj/InfoPlist.strings")
        for k in usageKeys { XCTAssertNotEqual(fr[k], en[k], k) }
    }

    func testMessageRendering() {
        XCTAssertEqual(UserMessage.render("Input moved from %@ to %@.", ["A", "B"]), "Input moved from A to B.")
        XCTAssertEqual(UserMessage.render("%2$@ puis %1$@", ["A", "B"]), "B puis A")
        XCTAssertEqual(UserMessage.render("%@ %%", ["50"]), "50 %")
        XCTAssertEqual(UserMessage.placeholderCount("%2$@ puis %1$@"), 2)
        XCTAssertEqual(UserMessage.placeholderCount("a %@ b %@"), 2)
        XCTAssertEqual(RaceGuardError.unknownModel(projectId: 0x91).description, "Unknown model (project 0x91): read-only.")
        XCTAssertEqual(hex16(0x0A00), "0x0A00")
    }
}
