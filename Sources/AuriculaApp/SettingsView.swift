// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
import AuriculaCore

/// The Settings window (⌘,): calibration, limiter mode, microphone,
/// per-headphone settings, and the earbuds section.
public struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var headphones: HeadphoneController

    public init(model: AppModel) {
        self.model = model
        headphones = model.headphones
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                scopeSection
                limiterModeSection
                calibrationSection
                micSection
                HeadphoneSection(controller: headphones)
            }
            .padding(20)
            .frame(maxWidth: 480, alignment: .leading)
        }
        .frame(width: 520, height: 560)
    }

    // MARK: - Per-headphone scope

    private var scopeSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                Picker(Loc.t("Settings for"), selection: $model.scope) {
                    Text(Loc.t("All headphones")).tag(AppModel.Scope.global)
                    Text(Loc.t("This headphone")).tag(AppModel.Scope.device)
                }
                .pickerStyle(.segmented)
                .disabled(model.output == nil)
                if model.scope == .device {
                    HStack {
                        Text(model.hasOverride
                             ? Loc.t("Own settings for this headphone.")
                             : Loc.t("Same as all headphones until you change something."))
                            .font(.caption).foregroundColor(.secondary)
                        Spacer()
                        if model.hasOverride {
                            Button(Loc.t("Use global settings")) { model.resetOverride() }.controlSize(.small)
                        }
                    }
                }
            }
        } label: { Label(Loc.t("Per-headphone settings"), systemImage: "headphones") }
    }

    // MARK: - Limiter mode (Simple / Precise)

    private var limiterModeSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Picker(Loc.t("Limiter mode"), selection: model.binding(\.useVolumeCap, \.useVolumeCap)) {
                    Text(Loc.t("Simple")).tag(true)   // volume cap
                    Text(Loc.t("Precise")).tag(false)  // signal limiter
                }
                .pickerStyle(.segmented)
                Text(modeDescription).font(.caption).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !LimiterController.signalLimiterAvailable {
                    Text(Loc.t("The signal limiter needs macOS 14.2 or later; the volume cap is used."))
                        .font(.caption).foregroundColor(.orange)
                }
            }
        } label: { Label(Loc.t("Limiter mode"), systemImage: "slider.horizontal.3") }
    }

    private var modeDescription: String {
        // useVolumeCap == true → "Simple" (volume cap); false → "Precise" (signal limiter).
        model.effective.useVolumeCap
            ? Loc.t("Simple: blocks the volume slider (no permission needed). The system volume cannot go above the maximum, but a very loud app can still sound loud.")
            : Loc.t("Precise: limits the sound itself (asks for audio access). The audio is analysed in real time and lowered when it would exceed the maximum.")
    }

    // MARK: - Calibration (advanced)

    private var calibrationSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                Stepper(value: model.binding(\.calibratedMaxDB, \.calibratedMaxDB), in: AudioSettings.calibrationRange, step: 1) {
                    Text(Loc.t("Calibration: full volume ≈ %@ dB", String(Int(model.binding(\.calibratedMaxDB, \.calibratedMaxDB).wrappedValue))))
                        .font(.callout)
                }
                Text(Loc.t("At what level does your headphone sound at maximum volume? Leave the default if you do not know."))
                    .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } label: { Label(Loc.t("Calibration"), systemImage: "gauge.with.needle") }
    }

    // MARK: - Microphone

    private var micSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                Toggle(Loc.t("Never use the headset microphone"), isOn: model.binding(\.blockHeadsetMic, \.blockHeadsetMic))
                Text(model.input.map { Loc.t("Input: %@", $0.name) } ?? Loc.t("No input device")).font(.caption)
                if let msg = model.micMessage { Text(msg).font(.caption).foregroundColor(.secondary) }
                Text(Loc.t("Keeps Bluetooth audio in high quality. An app that picks the headset microphone itself can still switch to call mode."))
                    .font(.caption2).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: { Label(Loc.t("Microphone"), systemImage: "mic.slash") }
    }
}

// MARK: - Earbuds section (AirReps / Nothing)

struct HeadphoneSection: View {
    @ObservedObject var controller: HeadphoneController
    @State private var newName = ""

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Button(Loc.t("Re-detect")) { controller.autoDetect() }
                        .controlSize(.small)
                        .disabled(controller.busy)
                    Spacer()
                }
                if let name = controller.deviceName { Text(name).font(.callout.bold()) }
                if let race = controller.race { raceView(race) }
                if let nothing = controller.nothing { nothingView(nothing) }
                Text(controller.status).font(.caption).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: { Label(Loc.t("Headphone controls"), systemImage: "slider.horizontal.3") }
    }

    @ViewBuilder
    private func raceView(_ s: RaceDeviceState) -> some View {
        if let b = s.battery {
            Text(Loc.t("Battery  L %@  R %@  Case %@", pct(b.left?.percent), pct(b.right?.percent), pct(b.caseLevel?.percent)))
                .font(.caption).monospacedDigit()
        }
        if let fw = s.firmwareVersion { Text(Loc.t("Firmware %@", fw)).font(.caption) }
        if let settings = s.settings {
            ForEach([YFYSetting.ancMode, .ancScene, .eqPreset, .gameMode, .earDetection,
                     .popup, .windNoise, .multipoint, .headTracking,
                     .doubleTapLeft, .doubleTapRight, .longPressLeft, .longPressRight,
                     .tripleTapLeft, .tripleTapRight, .fiveTapLeft, .fiveTapRight], id: \.rawValue) { setting in
                // Head tracking is hidden when the stored value is 0 (not supported by the device).
                if let raw = settings[setting.rawValue], setting != .headTracking || (1...3).contains(raw) {
                    settingRow(setting, raw: raw, projectId: s.checkDevice?.projectId)
                }
            }
        }
        if !controller.raceReadOnly {
            HStack {
                TextField(Loc.t("New name"), text: $newName).textFieldStyle(.roundedBorder)
                Button(Loc.t("Rename")) { controller.renameRace(newName) }.disabled(newName.isEmpty || controller.busy)
            }.controlSize(.small)
        } else {
            HStack {
                Text(Loc.t("Read-only")).font(.caption.bold()).foregroundColor(.orange)
                Spacer()
                Button(Loc.t("Copy raw answers")) { controller.copyDiagnostic() }.controlSize(.small)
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
            options = (0..<YFYEqPreset(byte: raw).count).map { (UInt16($0), Loc.t("Preset %@", String($0 + 1))) }
        }
        if !options.contains(where: { $0.0 == value }) { options.append((value, Loc.t("Value %@", String(value)))) }
        return Picker(Loc.t(setting.label), selection: Binding(get: { value }, set: { controller.writeRace(setting, $0) })) {
            ForEach(options, id: \.0) { Text(Loc.t($0.1)).tag($0.0) }
        }
        .font(.callout)
        .disabled(controller.raceReadOnly || controller.busy)
    }

    @ViewBuilder
    private func nothingView(_ s: NothingDeviceState) -> some View {
        if !s.battery.isEmpty {
            Text(Loc.t("Battery  %@", s.battery.map { "\(partName($0)) \($0.percent) %" }.joined(separator: "  ")))
                .font(.caption).monospacedDigit()
        }
        if let fw = s.firmware { Text(Loc.t("Firmware %@", fw)).font(.caption) }
        if let model = s.model {
            if !model.supportedANCModes.isEmpty {
                Picker(Loc.t("Noise control"), selection: Binding(get: { ancMode(s.anc) }, set: { m in
                    controller.nothingAction { try await $0.setANC(m) }
                })) {
                    ForEach(model.supportedANCModes, id: \.rawValue) { Text(Loc.t($0.label)).tag($0) }
                }.font(.callout).disabled(controller.busy)
            }
            if let eq = s.eqIndex {
                Picker(Loc.t("EQ"), selection: Binding(get: { eq }, set: { i in controller.nothingAction { try await $0.setEQ(i) } })) {
                    ForEach(model.eqPresets, id: \.0) { Text(Loc.t($0.1)).tag($0.0) }
                    if !model.eqPresets.contains(where: { $0.0 == eq }) { Text(Loc.t("Custom")).tag(eq) }
                }.font(.callout).disabled(controller.busy)
            }
            if let ll = s.lowLatency {
                Toggle(Loc.t("Low latency"), isOn: Binding(get: { ll }, set: { v in controller.nothingAction { try await $0.setLowLatency(v) } }))
                    .disabled(controller.busy)
            }
            if let ie = s.inEar {
                Toggle(Loc.t("In-ear detection"), isOn: Binding(get: { ie }, set: { v in controller.nothingAction { try await $0.setInEar(v) } }))
                    .disabled(controller.busy)
            }
        } else {
            Text(Loc.t("Read-only")).font(.caption.bold()).foregroundColor(.orange)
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
