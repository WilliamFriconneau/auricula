// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
import AuriculaCore

/// Earbuds sections of an output's inspector: automatic detection, detected model and the earbuds' own settings
/// (AirReps 0xAF project, Nothing / CMF). Write guards are in the controller and the core.
struct EarbudsSections: View {
    static let renameErrorID = "auricula.earbuds.renameError"

    @ObservedObject var controller: HeadphoneController
    @State private var newName = ""
    /// The name field stays hidden until asked for: a visible text field takes the focus
    /// when the window opens, which scrolls the form to the bottom.
    @State private var renaming = false
    @FocusState private var nameFocused: Bool
    /// Which earbud the tap controls are shown for.
    @State private var rightSide = false

    var body: some View {
        Group {
            if controller.demoDraft == nil, Permissions.state(.bluetooth) == .denied {
                Section {
                    LabeledContent {
                        Button(Loc.t("Open Settings…")) { Permissions.allow(.bluetooth) }
                    } label: {
                        Text(Loc.t("Bluetooth is not allowed: the earbuds settings cannot be read."))
                    }
                }
            }
            detectionSection
            if let race = controller.race { raceSections(race) }
            if let nothing = controller.nothing { nothingSections(nothing) }
        }
        .onAppear {
            guard let draft = controller.demoDraft else { return }
            newName = draft
            renaming = true
        }
    }

    // MARK: Renaming

    private var currentName: String { controller.race?.name ?? controller.deviceName ?? "" }

    private var canRename: Bool { !newName.isEmpty && newName != currentName && !controller.busy }

    private func rename() {
        guard canRename else { return }
        controller.renameRace(newName)
        renaming = false
    }

    // MARK: Detection

    private var readOnly: Bool {
        controller.raceReadOnly && controller.race != nil || controller.nothing != nil && !controller.nothingWritable
    }

    private var detectionSection: some View {
        Section {
            LabeledContent {
                Button(Loc.t("Re-detect")) { controller.autoDetect() }.disabled(controller.busy)
            } label: {
                Text(controller.deviceName ?? Loc.t("No earbuds detected"))
                Text(statusLine).foregroundStyle(Color.primary)
            }
            if readOnly { Label(Loc.t("Read-only"), systemImage: "lock") }
            if controller.race != nil, !controller.raceReadOnly {
                if renaming {
                    TextField(Loc.t("New name"), text: $newName)
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: .infinity)
                        .focused($nameFocused)
                        .accessibilityIdentifier("auricula.earbuds.name")
                        .onAppear { DispatchQueue.main.async { nameFocused = true } }
                        .onSubmit { rename() }
                        .onExitCommand { renaming = false }
                }
                HStack {
                    Spacer()
                    if renaming {
                        Button(Loc.t("Cancel"), role: .cancel) { renaming = false }
                            .keyboardShortcut(.cancelAction)
                            .accessibilityIdentifier("auricula.earbuds.cancel")
                        Button(Loc.t("Rename")) { rename() }
                            .disabled(!canRename)
                    } else {
                        Button(Loc.t("Rename…")) {
                            newName = currentName
                            renaming = true
                        }
                        .accessibilityIdentifier("auricula.earbuds.rename")
                    }
                }
                if let error = controller.renameError {
                    // The words keep the text colour: red text on a card is too faint to read.
                    Label {
                        Text(error)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.red)
                    }
                    .accessibilityIdentifier("auricula.earbuds.renameError")
                    .id(Self.renameErrorID)
                }
            }
        } footer: {
            Text(helpText).foregroundStyle(Color.primary)
        }
    }

    private var helpText: String {
        var text = Loc.t("Viewing changes nothing. After each change, Auricula checks that it was applied.")
        if let fw = controller.race?.firmwareVersion ?? controller.nothing?.firmware { text += "\n" + Loc.t("Firmware %@", fw) }
        return text
    }

    private var statusLine: String {
        if let race = controller.race, let line = batteryLine(race) { return line }
        if let n = controller.nothing, !n.battery.isEmpty {
            // The case gets its own line: a wrapped line would end on a lone separator.
            let part = { (e: NothingBatteryEntry) in "\(partName(e)) \(pct(e.percent))" }
            let buds = n.battery.filter { $0.part != .caseBox }.map(part).joined(separator: " · ")
            let box = n.battery.filter { $0.part == .caseBox }.map(part)
            return ([buds] + box).filter { !$0.isEmpty }.joined(separator: "\n")
        }
        return controller.status
    }

    // MARK: AirReps / Airoha (RACE)

    private static let soundSettings: [YFYSetting] = [.ancMode, .ancScene, .eqPreset, .gameMode, .windNoise, .headTracking]
    private static let leftControls: [YFYSetting] = [.doubleTapLeft, .tripleTapLeft, .fiveTapLeft, .longPressLeft]
    private static let rightControls: [YFYSetting] = [.doubleTapRight, .tripleTapRight, .fiveTapRight, .longPressRight]
    private static let stackedSettings: Set<YFYSetting> = [.longPressLeft, .longPressRight, .tripleTapLeft, .tripleTapRight]
    private static let connectionSettings: [YFYSetting] = [.multipoint, .popup, .earDetection]

    @ViewBuilder private func raceSections(_ s: RaceDeviceState) -> some View {
        if let settings = s.settings {
            let present: ([YFYSetting]) -> [YFYSetting] = { list in
                list.filter { setting in
                    // Head tracking is hidden when the stored value is 0 (not supported by the device).
                    guard let raw = settings[setting.rawValue] else { return false }
                    return setting != .headTracking || (1...3).contains(raw)
                }
            }
            let sound = present(Self.soundSettings)
            let controls = present(rightSide ? Self.rightControls : Self.leftControls)
            let connection = present(Self.connectionSettings)
            if !sound.isEmpty {
                Section(Loc.t("Sound")) {
                    ForEach(sound, id: \.rawValue) { setting in settingRow(setting, settings: settings, projectId: s.checkDevice?.projectId) }
                }
            }
            if !present(Self.leftControls + Self.rightControls).isEmpty {
                Section(Loc.t("Controls")) {
                    Picker(Loc.t("Controls"), selection: $rightSide) {
                        Text(Loc.t("Left")).tag(false)
                        Text(Loc.t("Right")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    ForEach(controls, id: \.rawValue) { setting in settingRow(setting, settings: settings, projectId: s.checkDevice?.projectId) }
                }
            }
            if !connection.isEmpty {
                Section(Loc.t("Connection")) {
                    ForEach(connection, id: \.rawValue) { setting in settingRow(setting, settings: settings, projectId: s.checkDevice?.projectId) }
                }
            }
        }
        if controller.raceReadOnly {
            Section {
                HStack {
                    Spacer()
                    Button(Loc.t("Copy raw answers")) { controller.copyDiagnostic() }
                }
            }
        }
    }

    private func batteryLine(_ s: RaceDeviceState) -> String? {
        guard let b = s.battery else { return nil }
        // A reading that is missing is left out: a lone separator helps nobody.
        let buds = [(Loc.t("Left"), b.left?.percent), (Loc.t("Right"), b.right?.percent)]
            .compactMap { name, percent in percent.map { "\(name) \(pct($0))" } }
            .joined(separator: " · ")
        // The case gets its own line: a wrapped line would end on a lone separator.
        let box: String
        if let level = b.caseLevel?.percent { box = Loc.t("Case %@", pct(level)) } else { box = "" }
        return [buds, box].filter { !$0.isEmpty }.joined(separator: "\n")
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

    @ViewBuilder private func settingRow(_ setting: YFYSetting, settings: YFYSettingsSnapshot, projectId: UInt8?) -> some View {
        let raw = settings[setting.rawValue] ?? 0
        let value = setting == .eqPreset ? UInt16(raw & 0x0F) : UInt16(raw)
        let locked = controller.raceReadOnly || controller.busy
        if let sw = switchValues(setting) {
            Toggle(Loc.t(setting.label),
                   isOn: Binding(get: { value == sw.on }, set: { controller.writeRace(setting, $0 ? sw.on : sw.off) }))
                .disabled(locked)
        } else if Self.stackedSettings.contains(setting) {
            // These values are too long to share a row with their label: they get a line of their own.
            VStack(alignment: .leading, spacing: 4) {
                Text(Loc.t(setting.label))
                picker(Loc.t(setting.label), options(for: setting, raw: raw, value: value, projectId: projectId),
                       Binding(get: { value }, set: { controller.writeRace(setting, $0) }))
                    .labelsHidden()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .disabled(locked)
        } else {
            picker(Loc.t(setting.label), options(for: setting, raw: raw, value: value, projectId: projectId),
                   Binding(get: { value }, set: { controller.writeRace(setting, $0) }))
                .disabled(locked)
        }
    }

    /// A pop-up button with its label.
    private func picker<T: Hashable>(_ title: String, _ options: [(T, String)], _ selection: Binding<T>) -> some View {
        Picker(title, selection: selection) {
            ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
        }
    }

    private func options(for setting: YFYSetting, raw: UInt8, value: UInt16, projectId: UInt8?) -> [(UInt16, String)] {
        var options = setting.options
        if setting == .ancScene, let p = projectId {
            options = RaceModelCatalog.sceneLabels(projectId: p).enumerated().map { (UInt16($0.offset + 1), $0.element) }
        }
        if setting == .eqPreset {
            options = (0..<YFYEqPreset(byte: raw).count).map { (UInt16($0), String($0 + 1)) }
        }
        if !options.contains(where: { $0.0 == value }) { options.append((value, Loc.t("Value %@", String(value)))) }
        return setting == .eqPreset ? options : options.map { ($0.0, Loc.t($0.1)) }
    }

    // MARK: Nothing / CMF

    @ViewBuilder private func nothingSections(_ s: NothingDeviceState) -> some View {
        if let model = s.model {
            let hasSound = !model.supportedANCModes.isEmpty || s.eqIndex != nil || s.lowLatency != nil
            if hasSound {
                Section(Loc.t("Sound")) {
                    if !model.supportedANCModes.isEmpty {
                        picker(Loc.t("Noise control"), model.supportedANCModes.map { ($0, Loc.t($0.label)) },
                               Binding(get: { ancMode(s.anc) }, set: { m in controller.nothingAction { try await $0.setANC(m) } }))
                    }
                    if let eq = s.eqIndex {
                        picker(Loc.t("EQ"), eqOptions(model, eq),
                               Binding(get: { eq }, set: { i in controller.nothingAction { try await $0.setEQ(i) } }))
                        if EqualizerStacking.warns(model.equalizer(eq)) { equalizerStackingWarning }
                    }
                    if let ll = s.lowLatency {
                        Toggle(Loc.t("Low latency"),
                               isOn: Binding(get: { ll }, set: { v in controller.nothingAction { try await $0.setLowLatency(v) } }))
                    }
                }
                .disabled(controller.busy)
            }
            if let ie = s.inEar {
                Section(Loc.t("Connection")) {
                    Toggle(Loc.t("In-ear detection"),
                           isOn: Binding(get: { ie }, set: { v in controller.nothingAction { try await $0.setInEar(v) } }))
                }
                .disabled(controller.busy)
            }
        }
    }

    private func eqOptions(_ model: NothingModel, _ eq: UInt8) -> [(UInt8, String)] {
        var opts = model.eqPresets.map { ($0.0, Loc.t($0.1)) }
        if !model.eqPresets.contains(where: { $0.0 == eq }) { opts.append((eq, Loc.t("Custom"))) }
        return opts
    }

    /// The earbuds already hold an equalizer the phone app set: two would add up.
    private var equalizerStackingWarning: some View {
        Label {
            Text(Loc.t("This equalizer comes from the Nothing app (Personal Sound, or a profile). Keep a single equalizer: two add up."))
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.secondary)
        }
        .font(.footnote)
        .foregroundStyle(Color.primary)
        .accessibilityIdentifier("auricula.earbuds.equalizerWarning")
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
