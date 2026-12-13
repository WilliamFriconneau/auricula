// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AuriculaCore

extension KnownOutput {
    /// Name shown to the user (an entry migrated without a name gets a generic label).
    var displayName: String { name.isEmpty ? Loc.t("Unnamed output") : name }

    var symbol: String {
        let s: String
        switch kind {
        case .bluetooth, .bluetoothLE: s = isHeadphone ? "headphones" : "wave.3.right"
        case .usb: s = "cable.connector"
        case .builtIn: s = canBeHeadphone ? "headphones" : "laptopcomputer"
        case .display: s = "display"
        default: s = "speaker.wave.2"
        }
        return s
    }

    /// Chip colour: coral for an output that can be a headphone, grey for the ones that never are.
    var chipKind: Theme.Chip { canBeHeadphone ? .coral : .gray }

    private var typeName: String {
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

    /// One short line: the type of output, and whether it is limited and at which level.
    var kindLine: String {
        guard canBeHeadphone else { return typeName }
        if isLimited { return Loc.t("%@ · limit %@", typeName, Loc.t("%@ dB", String(Int(targetDB.rounded())))) }
        return Loc.t("%@ · no limit", typeName)
    }
}

extension AppModel {
    /// Symbol and name of the active output, for the quick settings header.
    var activeSymbol: String {
        if let k = activeKnown { return k.symbol }
        return output == nil ? "speaker.slash" : "speaker.wave.2"
    }

    var activeChipKind: Theme.Chip { activeKnown?.chipKind ?? .gray }
}
