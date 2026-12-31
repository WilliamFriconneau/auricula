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

    /// A date written in the language of the interface, not in the region of the Mac. A French
    /// window on a Mac whose region is set elsewhere wrote a French date followed by "4:26 AM": the month
    /// came from the language and the clock from the region, and a sentence ended up half English.
    /// French takes the French region with it, which is also what gives a 24-hour clock: without it
    /// the sentence read "4:26", a time with neither morning nor afternoon. `DateFormatter` and not
    /// `Date.FormatStyle`: measured in the build machine, the format style wrote "4:26" for
    /// "fr_FR" while the formatter wrote "04:26", the same hour the rest of the system shows.
    static func date(_ date: Date, withTime: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.locale = displayLocale
        formatter.dateStyle = .medium
        formatter.timeStyle = withTime ? .short : .none
        return formatter.string(from: date)
    }

    private static var displayLocale: Locale {
        language == "fr" ? Locale(identifier: "fr_FR") : Locale(identifier: language)
    }

    /// "75%" in English, "75 %" in French.
    static func percent(_ value: Int) -> String { Loc.t("%@%%", String(value)) }

    /// Between the parts of a legend. A line may break before the dot, never after it. In the sound
    /// panel a legend that does not fit is split without any dot (LegendText).
    static let separator = " ·\u{00A0}"

    /// Language actually used for the interface (for checks and diagnostics).
    public static var language: String { bundle.preferredLocalizations.first ?? "en" }

    private static func lookup(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: key, table: nil)
    }
}
