// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
import AuriculaCore

/// "Earbuds" tab: automatic detection, detected model and the earbuds' own settings
/// (AirReps 0xAF project, Nothing / CMF). Write guards are in the controller and the core.
struct EarbudsPage: View {
    @ObservedObject var controller: HeadphoneController
    @State private var newName = ""
    @Environment(\.colorScheme) private var scheme
    private var t: Theme { Theme(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.cardSpacing) {
            detectionCard
            if let race = controller.race { raceCards(race) }
            if let nothing = controller.nothing { nothingCard(nothing) }
        }
    }

    // MARK: Detection

    private var detectionCard: some View {
        Card {
            HStack(spacing: Layout.chipGap) {
                IconChip(symbol: "airpods", kind: .blue, size: Layout.headerChip)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        NameText(name: controller.deviceName ?? Loc.t("No earbuds detected"), size: 13.5, weight: .semibold)
                            .lineLimit(1).truncationMode(.middle)
                        HelpButton(text: helpText)
                    }
                    Text(statusLine).font(Fonts.font(11.5)).foregroundColor(t.secondary)
                        .lineLimit(1).truncationMode(.tail)
                }
                Spacer(minLength: 8)
                if controller.raceReadOnly && controller.race != nil || controller.nothing != nil && !controller.nothingWritable {
                    Pill(text: Loc.t("Read-only"), tint: t.risk(.loud))
                }
                Button(Loc.t("Re-detect")) { controller.autoDetect() }
                    .buttonStyle(PillButtonStyle(primary: true, small: true))
                    .disabled(controller.busy)
            }
        }
    }

    private var helpText: String {
        var text = Loc.t("A read never changes the earbuds. Each change is read back to check it.")
        if let fw = controller.race?.firmwareVersion ?? controller.nothing?.firmware { text += "\n" + Loc.t("Firmware %@", fw) }
        return text
    }

    private var statusLine: String {
        if let race = controller.race, let line = batteryLine(race) { return line }
        if let n = controller.nothing, !n.battery.isEmpty {
            return n.battery.map { "\(partName($0)) \(pct($0.percent))" }.joined(separator: " · ")
        }
        return controller.status
    }

    private func group<C: View>(_ symbol: String, _ title: String, @ViewBuilder _ rows: @escaping () -> C) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                RowTitle(symbol: symbol, kind: .blue, title: title)
                Divider1()
                rows()
            }
        }
    }

    // MARK: AirReps / Airoha (RACE)

    private static let soundSettings: [YFYSetting] = [.ancMode, .ancScene, .eqPreset, .gameMode, .windNoise, .headTracking]
    private static let controlSettings: [YFYSetting] = [.doubleTapLeft, .doubleTapRight, .longPressLeft, .longPressRight,
                                                        .tripleTapLeft, .tripleTapRight, .fiveTapLeft, .fiveTapRight]
    private static let connectionSettings: [YFYSetting] = [.multipoint, .popup, .earDetection]

    @ViewBuilder private func raceCards(_ s: RaceDeviceState) -> some View {
        if let settings = s.settings {
            let present: ([YFYSetting]) -> [YFYSetting] = { list in
                list.filter { setting in
                    // Head tracking is hidden when the stored value is 0 (not supported by the device).
                    guard let raw = settings[setting.rawValue] else { return false }
                    return setting != .headTracking || (1...3).contains(raw)
                }
            }
            let sound = present(Self.soundSettings)
            let controls = present(Self.controlSettings)
            let connection = present(Self.connectionSettings)
            if !sound.isEmpty {
                group("speaker.wave.2", Loc.t("Sound")) {
                    ForEach(sound, id: \.rawValue) { setting in settingRow(setting, settings: settings, projectId: s.checkDevice?.projectId) }
                }
            }
            if !controls.isEmpty {
                group("hand.tap", Loc.t("Controls")) {
                    ForEach(controls, id: \.rawValue) { setting in settingRow(setting, settings: settings, projectId: s.checkDevice?.projectId) }
                }
            }
            if !connection.isEmpty {
                group("antenna.radiowaves.left.and.right", Loc.t("Connection")) {
                    ForEach(connection, id: \.rawValue) { setting in settingRow(setting, settings: settings, projectId: s.checkDevice?.projectId) }
                }
            }
        }
        if !controller.raceReadOnly {
            Card {
                HStack(spacing: Layout.chipGap) {
                    IconChip(symbol: "pencil", kind: .blue, size: Layout.rowChip)
                    TextField(Loc.t("New name"), text: $newName).textFieldStyle(.roundedBorder)
                    Button(Loc.t("Rename")) { controller.renameRace(newName) }
                        .buttonStyle(PillButtonStyle(primary: false, small: true))
                        .disabled(newName.isEmpty || controller.busy)
                }
            }
        } else if controller.race != nil {
            HStack {
                Spacer()
                Button(Loc.t("Copy raw answers")) { controller.copyDiagnostic() }
                    .buttonStyle(PillButtonStyle(primary: false, small: true))
            }
        }
    }

    private func batteryLine(_ s: RaceDeviceState) -> String? {
        guard let b = s.battery else { return nil }
        return Loc.t("Left %@ · Right %@ · Case %@", pct(b.left?.percent), pct(b.right?.percent), pct(b.caseLevel?.percent))
    }

    /// Two-state settings: (value when on, value when off).
    private func switchValues(_ setting: YFYSetting) -> (on: UInt16, off: UInt16)? {
        switch setting {
        case .gameMode, .windNoise, .earDetection: return (1, 0)
        case .popup: return (0, 1)
        case .multipoint: return (1, 2)
        default: return nil
        }
    }

    private func settingRow(_ setting: YFYSetting, settings: YFYSettingsSnapshot, projectId: UInt8?) -> some View {
        let raw = settings[setting.rawValue] ?? 0
        let value = setting == .eqPreset ? UInt16(raw & 0x0F) : UInt16(raw)
        let locked = controller.raceReadOnly || controller.busy
        return row(Loc.t(setting.label)) {
            if let sw = switchValues(setting) {
                Toggle("", isOn: Binding(get: { value == sw.on }, set: { controller.writeRace(setting, $0 ? sw.on : sw.off) }))
                    .labelsHidden().toggleStyle(CoralToggleStyle())
                    .disabled(locked)
            } else {
                MenuPicker(options: options(for: setting, raw: raw, value: value, projectId: projectId),
                           selection: Binding(get: { value }, set: { controller.writeRace(setting, $0) }))
                    .disabled(locked)
            }
        }
    }

    private func options(for setting: YFYSetting, raw: UInt8, value: UInt16, projectId: UInt8?) -> [(UInt16, String)] {
        var options = setting.options
        if setting == .ancScene, let p = projectId {
            options = RaceModelCatalog.sceneLabels(projectId: p).enumerated().map { (UInt16($0.offset + 1), $0.element) }
        }
        if setting == .eqPreset {
            options = (0..<YFYEqPreset(byte: raw).count).map { (UInt16($0), Loc.t("Preset %@", String($0 + 1))) }
        }
        if !options.contains(where: { $0.0 == value }) { options.append((value, Loc.t("Value %@", String(value)))) }
        return options.map { ($0.0, Loc.t($0.1)) }
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack(spacing: 12) {
            Text(label).font(Fonts.font(12.5)).foregroundColor(t.text).lineLimit(1)
            Spacer(minLength: 8)
            control()
        }
        .frame(minHeight: Layout.rowHeight)
    }

    // MARK: Nothing / CMF

    @ViewBuilder private func nothingCard(_ s: NothingDeviceState) -> some View {
        if let model = s.model {
            let hasSound = !model.supportedANCModes.isEmpty || s.eqIndex != nil || s.lowLatency != nil
            if hasSound {
                group("speaker.wave.2", Loc.t("Sound")) {
                    if !model.supportedANCModes.isEmpty {
                        row(Loc.t("Noise control")) {
                            MenuPicker(options: model.supportedANCModes.map { ($0, Loc.t($0.label)) },
                                       selection: Binding(get: { ancMode(s.anc) }, set: { m in
                                controller.nothingAction { try await $0.setANC(m) }
                            })).disabled(controller.busy)
                        }
                    }
                    if let eq = s.eqIndex {
                        row(Loc.t("EQ")) {
                            MenuPicker(options: eqOptions(model, eq), selection: Binding(get: { eq }, set: { i in controller.nothingAction { try await $0.setEQ(i) } }))
                                .disabled(controller.busy)
                        }
                    }
                    if let ll = s.lowLatency {
                        row(Loc.t("Low latency")) {
                            Toggle("", isOn: Binding(get: { ll }, set: { v in controller.nothingAction { try await $0.setLowLatency(v) } }))
                                .labelsHidden().toggleStyle(CoralToggleStyle()).disabled(controller.busy)
                        }
                    }
                }
            }
            if let ie = s.inEar {
                group("antenna.radiowaves.left.and.right", Loc.t("Connection")) {
                    row(Loc.t("In-ear detection")) {
                        Toggle("", isOn: Binding(get: { ie }, set: { v in controller.nothingAction { try await $0.setInEar(v) } }))
                            .labelsHidden().toggleStyle(CoralToggleStyle()).disabled(controller.busy)
                    }
                }
            }
        }
    }

    private func eqOptions(_ model: NothingModel, _ eq: UInt8) -> [(UInt8, String)] {
        var opts = model.eqPresets.map { ($0.0, Loc.t($0.1)) }
        if !model.eqPresets.contains(where: { $0.0 == eq }) { opts.append((eq, Loc.t("Custom"))) }
        return opts
    }

    private func ancMode(_ s: NothingANCState?) -> NothingANCMode {
        switch s {
        case .transparency: return .transparency
        case .anc(let level): return NothingANCMode(rawValue: level) ?? .high
        default: return .off
        }
    }

    private func partName(_ e: NothingBatteryEntry) -> String {
        switch e.part {
        case .left: return Loc.t("Left")
        case .right: return Loc.t("Right")
        case .caseBox: return Loc.t("Case")
        case .single, .none: return Loc.t("Battery")
        }
    }

    /// Percentage with the local convention (a no-break space before "%" in French).
    private func pct(_ v: Int?) -> String {
        v.map { Loc.language == "fr" ? "\($0)\u{00A0}%" : "\($0)%" } ?? "–"
    }
}
