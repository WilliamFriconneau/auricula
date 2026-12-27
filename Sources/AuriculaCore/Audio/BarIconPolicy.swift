// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The SF Symbol of the menu bar icon: it follows the active output, then the volume.
public enum BarIconPolicy {
    /// The fixed width of the menu bar image slot, in points. The symbols of the outputs and
    /// of the volume waves have different natural widths; without one slot the item moves.
    public static let slotWidth: Double = 22

    /// Symbol names, never shown as text.
    private enum Symbol {
        static let slashed = "speaker.slash.fill"
        static let headphones = "headphones"
        static let box = "hifispeaker.2.fill"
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
        if muted || (volume.map { $0 < 0.005 } ?? false) { return Symbol.slashed }
        if let device = deviceSymbol(name: name, transport: transport, isHeadphone: isHeadphone) { return device }
        guard let volume else { return Symbol.wave2 }
        if volume < 0.33 { return Symbol.wave1 }
        if volume < 0.66 { return Symbol.wave2 }
        return Symbol.wave3
    }

    /// What VoiceOver reads for the icon: the state the symbol shows, in the same order. Muted
    /// when the slash is drawn; the name of the output when a device symbol is drawn; otherwise the
    /// volume as a percentage, or "not readable" when the output gives no value. `%@%%` is filled
    /// by the app's percent translation, so French keeps its space before the sign.
    public static func speech(name: String, transport: OutputTransport, isHeadphone: Bool,
                              volume: Double?, muted: Bool) -> UserMessage {
        if muted || (volume.map { $0 < 0.005 } ?? false) { return UserMessage("Auricula, muted") }
        if deviceSymbol(name: name, transport: transport, isHeadphone: isHeadphone) != nil {
            return UserMessage("Auricula, output: %@", name)
        }
        guard let volume else { return UserMessage("Auricula, volume not readable") }
        let clamped = volume.isFinite ? min(1, max(0, volume)) : 0
        return UserMessage("Auricula, volume %@%%", String(Int(clamped * 100)))
    }

    /// The symbol of an output in its tile and its inspector. An output the user marked as a
    /// headphone shows a headphone (or its AirPods symbol), never a speaker; a real speaker keeps
    /// its own symbol. The transport alone only decides for an output not marked as a headphone.
    public static func tileSymbol(name: String, transport: OutputTransport, isHeadphone: Bool,
                                  canBeHeadphone: Bool) -> String {
        if let own = deviceSymbol(name: name, transport: transport, isHeadphone: isHeadphone) { return own }
        let symbol: String
        switch transport {
        case .usb: symbol = "cable.connector"
        case .builtIn: symbol = canBeHeadphone ? Symbol.headphones : "laptopcomputer"
        case .display: symbol = "display"
        default: symbol = "speaker.wave.2"
        }
        return symbol
    }

    /// The symbol of an output that has its own (headphones, AirPods, Bluetooth speaker),
    /// used by the menu bar and by the list of outputs. Nil for speakers and screens.
    public static func deviceSymbol(name: String, transport: OutputTransport, isHeadphone: Bool) -> String? {
        let bluetooth = transport == .bluetooth || transport == .bluetoothLE
        if bluetooth, let airpods = airPodsSymbol(name) { return airpods }
        let wired = (transport == .builtIn || transport == .usb) && isHeadphone
            || transport == .builtIn && OutputDevicePolicy.shouldAct(name: name, transport: transport)
        if wired || (bluetooth && isHeadphone) { return Symbol.headphones }
        return bluetooth ? Symbol.box : nil
    }



    private static func airPodsSymbol(_ name: String) -> String? {
        let lower = name.lowercased()
        guard lower.contains("airpods") else { return nil }
        if lower.contains("max") { return Symbol.airpodsMax }
        if lower.contains("pro") { return Symbol.airpodsPro }
        return Symbol.airpods
    }
}
