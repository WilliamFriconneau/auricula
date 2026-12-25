// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AuriculaCore

extension KnownOutput {
    /// Name shown to the user (an entry migrated without a name gets a generic label).
    var displayName: String { name.isEmpty ? Loc.t("Unnamed output") : name }

    var symbol: String {
        if let own = BarIconPolicy.deviceSymbol(name: name, transport: kind, isHeadphone: isHeadphone) { return own }
        let s: String
        switch kind {
        case .usb: s = "cable.connector"
        case .builtIn: s = canBeHeadphone ? "headphones" : "laptopcomputer"
        case .display: s = "display"
        default: s = "speaker.wave.2"
        }
        return s
    }

    /// The type of output, in one or two words.
    var typeName: String {
        switch kind {
        case .bluetooth: return Loc.t("Bluetooth")
        case .bluetoothLE: return Loc.t("Bluetooth LE")
        case .usb: return Loc.t("USB")
        case .builtIn: return Loc.t("Built-in")
        case .display: return Loc.t("Display or HDMI")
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
