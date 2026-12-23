// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import AuriculaCore

/// Localized text. Keys are the English strings; translations live in
/// `Resources/<lang>.lproj/Localizable.strings` (package resources, `Bundle.module`).
/// The language follows the Mac's preferred languages; English is the fallback.
public enum Loc {
    static let bundle: Bundle = .module

    /// Translates `key` and fills its `%@` / `%n$@` placeholders.
    public static func t(_ key: String, _ arguments: String...) -> String {
        UserMessage.render(lookup(key), arguments)
    }

    public static func t(_ message: UserMessage) -> String {
        UserMessage.render(lookup(message.format), message.arguments)
    }

    /// User-facing text for any error.
    public static func describe(_ error: Error) -> String {
        if let e = error as? UserFacingError { return t(e.message) }
        return (error as NSError).localizedDescription
    }

    /// A level as shown everywhere: "80 dB".
    static func decibels(_ value: Double) -> String { Loc.t("%@ dB", String(Int(value.rounded()))) }

    /// "75%" in English, "75 %" in French.
    static func percent(_ value: Int) -> String { Loc.t("%@%%", String(value)) }

    /// Language actually used for the interface (for checks and diagnostics).
    public static var language: String { bundle.preferredLocalizations.first ?? "en" }

    private static func lookup(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: key, table: nil)
    }
}
