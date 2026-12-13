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
        VStack(alignment: .leading, spacing: 10) {
            detectionCard
            if let race = controller.race { raceCards(race) }
            if let nothing = controller.nothing { nothingCard(nothing) }
        }
    }

    // MARK: Detection

    private var detectionCard: some View {
        Card(padding: 12) {
            HStack(spacing: 10) {
                IconChip(symbol: "airpods", kind: .blue, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(controller.deviceName ?? Loc.t("No earbuds detected")).font(Fonts.font(13.5, .semibold)).lineLimit(1)
                    Text(controller.status).font(Fonts.font(11.5)).foregroundColor(t.secondary)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if controller.raceReadOnly && controller.race != nil || controller.nothing != nil && !controller.nothingWritable {
                    Text(Loc.t("Read-only")).font(Fonts.font(11, .semibold)).foregroundColor(t.risk(.loud))
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Capsule().fill(t.risk(.loud).opacity(0.16))).fixedSize()
                }
                Button(Loc.t("Re-detect")) { controller.autoDetect() }
                    .buttonStyle(PillButtonStyle(primary: true, small: true))
                    .disabled(controller.busy)
            }
        }
    }

    // MARK: AirReps / Airoha (RACE)

    @ViewBuilder private func raceCards(_ s: RaceDeviceState) -> some View {
        if s.battery != nil || s.firmwareVersion != nil {
            Card(padding: 12) {
                HStack(spacing: 10) {
                    IconChip(symbol: "battery.75", kind: .green, size: 24)
                    if let b = s.battery {
                        Text(Loc.t("Battery  L %@  R %@  Case %@", pct(b.left?.percent), pct(b.right?.percent), pct(b.caseLevel?.percent)))
                            .font(Fonts.font(12.5)).monospacedDigit().lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    if let fw = s.firmwareVersion {
                        Text(Loc.t("Firmware %@", fw)).font(Fonts.font(12)).foregroundColor(t.secondary).lineLimit(1)
                    }
                }
            }
        }
        if let settings = s.settings {
            let shown = [YFYSetting.ancMode, .ancScene, .eqPreset, .gameMode, .earDetection,
                         .popup, .windNoise, .multipoint, .headTracking,
                         .doubleTapLeft, .doubleTapRight, .longPressLeft, .longPressRight,
                         .tripleTapLeft, .tripleTapRight, .fiveTapLeft, .fiveTapRight]
                .filter { setting in
                    // Head tracking is hidden when the stored value is 0 (not supported by the device).
                    guard let raw = settings[setting.rawValue] else { return false }
                    return setting != .headTracking || (1...3).contains(raw)
                }
            Card(padding: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(shown, id: \.rawValue) { setting in
                        if let raw = settings[setting.rawValue] {
                            settingCell(setting, raw: raw, projectId: s.checkDevice?.projectId)
                        }
                    }
                }
            }
        }
        if !controller.raceReadOnly {
            Card(padding: 12) {
                HStack(spacing: 10) {
                    IconChip(symbol: "pencil", kind: .amber, size: 24)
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

    private func settingCell(_ setting: YFYSetting, raw: UInt8, projectId: UInt8?) -> some View {
        let value = setting == .eqPreset ? UInt16(raw & 0x0F) : UInt16(raw)
        var options = setting.options
        if setting == .ancScene, let p = projectId {
            options = RaceModelCatalog.sceneLabels(projectId: p).enumerated().map { (UInt16($0.offset + 1), $0.element) }
        }
        if setting == .eqPreset {
            options = (0..<YFYEqPreset(byte: raw).count).map { (UInt16($0), Loc.t("Preset %@", String($0 + 1))) }
        }
        if !options.contains(where: { $0.0 == value }) { options.append((value, Loc.t("Value %@", String(value)))) }
        return cell(Loc.t(setting.label)) {
            Picker("", selection: Binding(get: { value }, set: { controller.writeRace(setting, $0) })) {
                ForEach(options, id: \.0) { Text(Loc.t($0.1)).tag($0.0) }
            }
            .labelsHidden()
            .disabled(controller.raceReadOnly || controller.busy)
        }
    }

    private func cell<C: View>(_ label: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack(spacing: 12) {
            Text(label).font(Fonts.font(12.5)).foregroundColor(t.text)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            control().controlSize(.small).fixedSize()
        }
    }

    // MARK: Nothing / CMF

    @ViewBuilder private func nothingCard(_ s: NothingDeviceState) -> some View {
        if !s.battery.isEmpty || s.firmware != nil {
            Card(padding: 12) {
                HStack(spacing: 10) {
                    IconChip(symbol: "battery.75", kind: .green, size: 24)
                    if !s.battery.isEmpty {
                        Text(Loc.t("Battery  %@", s.battery.map { "\(partName($0)) \($0.percent) %" }.joined(separator: "  ")))
                            .font(Fonts.font(12.5)).monospacedDigit().lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    if let fw = s.firmware { Text(Loc.t("Firmware %@", fw)).font(Fonts.font(12)).foregroundColor(t.secondary) }
                }
            }
        }
        if let model = s.model {
            Card(padding: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    if !model.supportedANCModes.isEmpty {
                        cell(Loc.t("Noise control")) {
                            Picker("", selection: Binding(get: { ancMode(s.anc) }, set: { m in
                                controller.nothingAction { try await $0.setANC(m) }
                            })) {
                                ForEach(model.supportedANCModes, id: \.rawValue) { Text(Loc.t($0.label)).tag($0) }
                            }.labelsHidden().disabled(controller.busy)
                        }
                    }
                    if let eq = s.eqIndex {
                        cell(Loc.t("EQ")) {
                            Picker("", selection: Binding(get: { eq }, set: { i in controller.nothingAction { try await $0.setEQ(i) } })) {
                                ForEach(model.eqPresets, id: \.0) { Text(Loc.t($0.1)).tag($0.0) }
                                if !model.eqPresets.contains(where: { $0.0 == eq }) { Text(Loc.t("Custom")).tag(eq) }
                            }.labelsHidden().disabled(controller.busy)
                        }
                    }
                    if let ll = s.lowLatency {
                        Toggle(isOn: Binding(get: { ll }, set: { v in controller.nothingAction { try await $0.setLowLatency(v) } })) {
                            Text(Loc.t("Low latency")).font(Fonts.font(12.5))
                        }
                        .toggleStyle(CoralToggleStyle()).disabled(controller.busy)
                    }
                    if let ie = s.inEar {
                        Toggle(isOn: Binding(get: { ie }, set: { v in controller.nothingAction { try await $0.setInEar(v) } })) {
                            Text(Loc.t("In-ear detection")).font(Fonts.font(12.5))
                        }
                        .toggleStyle(CoralToggleStyle()).disabled(controller.busy)
                    }
                }
            }
        }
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
        case .left: return Loc.t("L")
        case .right: return Loc.t("R")
        case .caseBox: return Loc.t("Case")
        case .single, .none: return Loc.t("Battery")
        }
    }

    private func pct(_ v: Int?) -> String { v.map { Loc.t("%@ %%", String($0)) } ?? "–" }
}
