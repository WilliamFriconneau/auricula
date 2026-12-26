// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AuriculaCore

extension KnownOutput {
    /// Name shown to the user (an entry migrated without a name gets a generic label).
    var displayName: String { name.isEmpty ? Loc.t("Unnamed output") : name }

    var symbol: String {
        if let own = BarIconPolicy.deviceSymbol(name: name, transport: kind, isHeadphone: isHeadphone) { return own }
        return plainSymbol
    }

    /// The icon of the kind alone. Two entries that carry the same name are told apart by their
    /// tile, and a tile that showed a headphone next to "Type: Bluetooth" said two things at once:
    /// whether the output is marked as a headphone is a setting, and its switch says it.
    var typeSymbol: String {
        if let own = BarIconPolicy.deviceSymbol(name: name, transport: kind, isHeadphone: false) { return own }
        return plainSymbol
    }

    private var plainSymbol: String {
        // A symbol name is not a sentence: it is written to a variable, never returned as a literal,
        // so the translation check does not take it for a word to translate.
        let symbol: String
        switch kind {
        case .usb: symbol = "cable.connector"
        case .builtIn: symbol = canBeHeadphone ? "headphones" : "laptopcomputer"
        case .display: symbol = "display"
        default: symbol = "speaker.wave.2"
        }
        return symbol
    }

    /// The type of output, in one or two words.
    var typeName: String {
        switch kind {
        case .bluetooth: return Loc.t("Bluetooth")
        case .bluetoothLE: return Loc.t("Bluetooth LE")
        case .usb: return Loc.t("USB")
        case .builtIn: return Loc.t("Built-in")
        // A type is one answer: "display or HDMI" answered a question with a choice.
        case .display: return Loc.t("Display")
        case .virtual, .aggregate, .autoAggregate: return Loc.t("Virtual")
        default: return Loc.t("Other output")
        }
    }
}

extension RiskCategory {
    var title: String {
        switch self {
        case .safe: return Loc.t("Moderate")
        case .loud: return Loc.t("High")
        case .risky: return Loc.t("Dangerous")
        }
    }

    /// One shape per category: the meaning never depends on colour alone.
    var symbol: String {
        let s: String
        switch self {
        case .safe: s = "checkmark.circle.fill"
        case .loud: s = "exclamationmark.triangle.fill"
        case .risky: s = "exclamationmark.octagon.fill"
        }
        return s
    }

    var color: Color {
        switch self {
        case .safe: return .green
        case .loud: return .orange
        case .risky: return .red
        }
    }
}
