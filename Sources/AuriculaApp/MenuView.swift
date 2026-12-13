// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
import AuriculaCore

public struct MenuView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var headphones: HeadphoneController

    public init(model: AppModel) {
        self.model = model
        headphones = model.headphones
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            scopePicker
            limiterBox
            micBox
            HeadphoneSection(controller: headphones)
            footer
        }
        .padding(12)
        .frame(width: 360)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: "headphones")
            VStack(alignment: .leading, spacing: 2) {
                Text("Auricula").font(.headline)
                Text(model.output.map { "Output: \($0.name)" } ?? "No output device")
                    .font(.caption).foregroundColor(.secondary).lineLimit(1)
            }
            Spacer()
        }
    }

    private var scopePicker: some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker("Settings for", selection: $model.scope) {
                Text("All headphones").tag(AppModel.Scope.global)
                Text("This headphone").tag(AppModel.Scope.device)
            }
            .pickerStyle(.segmented)
            .disabled(model.output == nil)
            if model.scope == .device {
                HStack {
                    Text(model.hasOverride ? "Own settings for this headphone." : "Same as global until you change something.")
                        .font(.caption).foregroundColor(.secondary)
                    Spacer()
                    if model.hasOverride { Button("Use global") { model.resetOverride() }.controlSize(.small) }
                }
            }
        }
    }

    private var limiterBox: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Limit output level", isOn: model.binding(\.limiterEnabled, \.limiterEnabled))
                HStack {
                    Text("Maximum")
                    Slider(value: model.binding(\.targetDB, \.targetDB), in: AudioSettings.targetRange, step: 1)
                    Text("\(Int(model.binding(\.targetDB, \.targetDB).wrappedValue)) dB").monospacedDigit().frame(width: 52, alignment: .trailing)
                }
                Stepper(value: model.binding(\.calibratedMaxDB, \.calibratedMaxDB), in: AudioSettings.calibrationRange, step: 1) {
                    Text("Calibration: full scale at 100 % ≈ \(Int(model.binding(\.calibratedMaxDB, \.calibratedMaxDB).wrappedValue)) dB")
                        .font(.callout)
                }
                Toggle("Volume cap only (no audio capture)", isOn: model.binding(\.useVolumeCap, \.useVolumeCap))
                    .font(.callout)
                if !LimiterController.signalLimiterAvailable {
                    Text("The signal limiter needs macOS 14.2 or later; the volume cap is used.")
                        .font(.caption).foregroundColor(.orange)
                }
                HStack {
                    Circle().fill(model.limiterMode == .off ? Color.secondary : Color.green).frame(width: 7, height: 7)
                    Text(model.limiterMode.label).font(.caption)
                    Spacer()
                    if let level = model.estimatedLevel {
                        Text("≈ \(Int(level.rounded())) dB (estimate)").font(.caption).monospacedDigit()
                    }
                }
                Text("Levels are estimates from your calibration; macOS cannot measure the sound at your ear.")
                    .font(.caption2).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } label: { Label("Output limiter", systemImage: "speaker.wave.2") }
    }

    private var micBox: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Never use the headset microphone", isOn: model.binding(\.blockHeadsetMic, \.blockHeadsetMic))
                Text(model.input.map { "Input: \($0.name)" } ?? "No input device").font(.caption)
                if let msg = model.micMessage { Text(msg).font(.caption).foregroundColor(.secondary) }
                Text("Keeps Bluetooth audio in high quality. An app that picks the headset microphone itself can still switch to call mode.")
                    .font(.caption2).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: { Label("Microphone", systemImage: "mic.slash") }
    }

    private var footer: some View {
        HStack {
            Text("Auricula \(AuriculaInfo.version) · GPL-3.0").font(.caption2).foregroundColor(.secondary)
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }.controlSize(.small)
        }
    }
}

struct HeadphoneSection: View {
    @ObservedObject var controller: HeadphoneController
    @State private var newName = ""

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Button("Read AirReps / Airoha") { controller.readRace() }
                    Button("Read Nothing / CMF") { controller.readNothing() }
                }
                .controlSize(.small)
                .disabled(controller.busy)
                if let name = controller.deviceName { Text(name).font(.callout.bold()) }
                if let race = controller.race { raceView(race) }
                if let nothing = controller.nothing { nothingView(nothing) }
                Text(controller.status).font(.caption).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: { Label("Headphone controls", systemImage: "slider.horizontal.3") }
    }

    @ViewBuilder
    private func raceView(_ s: RaceDeviceState) -> some View {
        if let b = s.battery {
            Text("Battery  L \(pct(b.left?.percent))  R \(pct(b.right?.percent))  Case \(pct(b.caseLevel?.percent))")
                .font(.caption).monospacedDigit()
        }
        if let fw = s.firmwareVersion { Text("Firmware \(fw)").font(.caption) }
        if let settings = s.settings {
            ForEach([YFYSetting.ancMode, .ancScene, .eqPreset, .gameMode, .earDetection,
                     .doubleTapLeft, .doubleTapRight, .longPressLeft, .longPressRight,
                     .tripleTapLeft, .tripleTapRight], id: \.rawValue) { setting in
                if let raw = settings[setting.rawValue] { settingRow(setting, raw: raw, projectId: s.checkDevice?.projectId) }
            }
        }
        if !controller.raceReadOnly {
            HStack {
                TextField("New name", text: $newName).textFieldStyle(.roundedBorder)
                Button("Rename") { controller.renameRace(newName) }.disabled(newName.isEmpty || controller.busy)
            }.controlSize(.small)
        } else {
            HStack {
                Text("Read-only").font(.caption.bold()).foregroundColor(.orange)
                Spacer()
                Button("Copy raw answers") { controller.copyDiagnostic() }.controlSize(.small)
            }
        }
    }

    private func settingRow(_ setting: YFYSetting, raw: UInt8, projectId: UInt8?) -> some View {
        let value = setting == .eqPreset ? UInt16(raw & 0x0F) : UInt16(raw)
        var options = setting.options
        if setting == .ancScene, let p = projectId {
            options = RaceModelCatalog.sceneLabels(projectId: p).enumerated().map { (UInt16($0.offset + 1), $0.element) }
        }
        if setting == .eqPreset {
            options = (0..<YFYEqPreset(byte: raw).count).map { (UInt16($0), "Preset \($0 + 1)") }
        }
        if !options.contains(where: { $0.0 == value }) { options.append((value, "Value \(value)")) }
        return Picker(setting.label, selection: Binding(get: { value }, set: { controller.writeRace(setting, $0) })) {
            ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
        }
        .font(.callout)
        .disabled(controller.raceReadOnly || controller.busy)
    }

    @ViewBuilder
    private func nothingView(_ s: NothingDeviceState) -> some View {
        if !s.battery.isEmpty {
            Text("Battery  " + s.battery.map { "\(partName($0)) \($0.percent) %" }.joined(separator: "  "))
                .font(.caption).monospacedDigit()
        }
        if let fw = s.firmware { Text("Firmware \(fw)").font(.caption) }
        if let model = s.model {
            if !model.supportedANCModes.isEmpty {
                Picker("Noise control", selection: Binding(get: { ancMode(s.anc) }, set: { m in
                    controller.nothingAction { try await $0.setANC(m) }
                })) {
                    ForEach(model.supportedANCModes, id: \.rawValue) { Text($0.label).tag($0) }
                }.font(.callout).disabled(controller.busy)
            }
            if let eq = s.eqIndex {
                Picker("EQ", selection: Binding(get: { eq }, set: { i in controller.nothingAction { try await $0.setEQ(i) } })) {
                    ForEach(model.eqPresets, id: \.0) { Text($0.1).tag($0.0) }
                    if !model.eqPresets.contains(where: { $0.0 == eq }) { Text("Custom").tag(eq) }
                }.font(.callout).disabled(controller.busy)
            }
            if let ll = s.lowLatency {
                Toggle("Low latency", isOn: Binding(get: { ll }, set: { v in controller.nothingAction { try await $0.setLowLatency(v) } }))
                    .disabled(controller.busy)
            }
            if let ie = s.inEar {
                Toggle("In-ear detection", isOn: Binding(get: { ie }, set: { v in controller.nothingAction { try await $0.setInEar(v) } }))
                    .disabled(controller.busy)
            }
        } else {
            Text("Read-only").font(.caption.bold()).foregroundColor(.orange)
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
        case .left: return "L"
        case .right: return "R"
        case .caseBox: return "Case"
        case .single, .none: return "Battery"
        }
    }

    private func pct(_ v: Int?) -> String { v.map { "\($0) %" } ?? "–" }
}
