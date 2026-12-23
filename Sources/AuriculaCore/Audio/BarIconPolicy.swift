// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The SF Symbol of the menu bar icon: it follows the active output, then the volume.
public enum BarIconPolicy {
    /// Symbol names, never shown as text.
    private enum Symbol {
        static let slashed = "speaker.slash.fill"
        static let headphones = "headphones"
        static let box = "hifispeaker.fill"
        static let wave1 = "speaker.wave.1.fill"
        static let wave2 = "speaker.wave.2.fill"
        static let wave3 = "speaker.wave.3.fill"
        static let airpods = "airpods"
        static let airpodsPro = "airpodspro"
        static let airpodsMax = "airpodsmax"
    }

    public static func symbol(name: String, transport: OutputTransport, isHeadphone: Bool,
                              volume: Double?, muted: Bool) -> String {
        // An unreadable volume is not a silent one: it must never look muted.
        let silent = muted || (volume.map { $0 < 0.005 } ?? false)
        let bluetooth = transport == .bluetooth || transport == .bluetoothLE
        if bluetooth, let airpods = airPodsSymbol(name) {
            return silent ? Symbol.slashed : airpods
        }
        let wired = (transport == .builtIn || transport == .usb) && isHeadphone
            || transport == .builtIn && OutputDevicePolicy.shouldAct(name: name, transport: transport)
        if wired || (bluetooth && isHeadphone) {
            return silent ? Symbol.slashed : Symbol.headphones
        }
        if silent { return Symbol.slashed }
        if bluetooth { return Symbol.box }
        guard let volume else { return Symbol.wave2 }
        if volume < 0.33 { return Symbol.wave1 }
        if volume < 0.66 { return Symbol.wave2 }
        return Symbol.wave3
    }

    private static func airPodsSymbol(_ name: String) -> String? {
        let lower = name.lowercased()
        guard lower.contains("airpods") else { return nil }
        if lower.contains("max") { return Symbol.airpodsMax }
        if lower.contains("pro") { return Symbol.airpodsPro }
        return Symbol.airpods
    }
}
