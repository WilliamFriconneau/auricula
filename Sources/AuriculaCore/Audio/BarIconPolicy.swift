// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The SF Symbol of the menu bar icon: it follows the active output, then the volume.
public enum BarIconPolicy {
    public static func symbol(name: String, transport: OutputTransport, isHeadphone: Bool,
                              volume: Double?, muted: Bool) -> String {
        // An unreadable volume is not a silent one: it must never look muted.
        let silent = muted || (volume.map { $0 < 0.005 } ?? false)
        let bluetooth = transport == .bluetooth || transport == .bluetoothLE
        if bluetooth, let airpods = airPodsSymbol(name) {
            return silent ? "speaker.slash.fill" : airpods
        }
        let wired = (transport == .builtIn || transport == .usb) && isHeadphone
            || transport == .builtIn && OutputDevicePolicy.shouldAct(name: name, transport: transport)
        if wired || (bluetooth && isHeadphone) {
            return silent ? "speaker.slash.fill" : "headphones"
        }
        if silent { return "speaker.slash.fill" }
        if bluetooth { return "hifispeaker.fill" }
        guard let volume else { return "speaker.wave.2.fill" }
        if volume < 0.33 { return "speaker.wave.1.fill" }
        if volume < 0.66 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    private static func airPodsSymbol(_ name: String) -> String? {
        let lower = name.lowercased()
        guard lower.contains("airpods") else { return nil }
        if lower.contains("max") { return "airpodsmax" }
        if lower.contains("pro") { return "airpodspro" }
        return "airpods"
    }
}
