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

    /// One short line about the type of output.
    var kindLine: String {
        let base: String
        switch kind {
        case .bluetooth: base = Loc.t("Bluetooth")
        case .bluetoothLE: base = Loc.t("Bluetooth LE")
        case .usb: base = Loc.t("USB")
        case .builtIn: base = Loc.t("Built-in")
        case .display: base = Loc.t("Display or HDMI")
        case .virtual, .aggregate, .autoAggregate: base = Loc.t("Virtual")
        default: base = Loc.t("Other output")
        }
        return canBeHeadphone ? base : Loc.t("%@ · never limited", base)
    }
}

extension AppModel {
    /// Symbol and name of the active output, for the quick settings header.
    var activeSymbol: String {
        if let k = activeKnown { return k.symbol }
        return output == nil ? "speaker.slash" : "speaker.wave.2"
    }
}
