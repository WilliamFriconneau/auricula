// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
import AuriculaCore

/// The menu bar panel: the layout of the macOS Sound module — the volume slider under the
/// active device name, the list of outputs with icons and a checkmark, the inputs behind a
/// disclosure row, then the Auricula controls and the Sound settings. Native controls only;
/// the same texts in French and English; every control carries its VoiceOver label.
public struct SoundPanel: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var inputsExpanded = false

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !model.store.global.appleSoundHintShown { hint }
            header
            volume
            Divider().opacity(0.5)
            outputsSection
            Divider().opacity(0.5)
            inputsSection
            if !limitedOutputs.isEmpty || model.micMessage != nil || model.headsetMicPresent
                || model.route == .ddc {
                Divider().opacity(0.5)
                auriculaSection
            }
            Divider().opacity(0.5)
            footer
        }
        .padding(16)
        .frame(width: 340)
        .background(PanelBackground())
        .onAppear { model.panelOpened() }
    }

    // MARK: First launch

    /// How to replace the system Sound button: the user hides it themselves, Auricula only
    /// opens the right screen and says what to change. No system setting is touched.
    private var hint: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles.rectangle.stack")
                    .foregroundStyle(.tint)
                Text(Loc.t("Replace the system Sound button"))
                    .font(.headline)
            }
            Text(Loc.t("In System Settings, open Control Center and set “Sound” in the menu bar to “Don't show in menu bar”. Auricula then plays that role."))
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                HStack {
                Button(Loc.t("Open System Settings")) {
                    dismiss()
                    model.openControlCenterSettings()
                }
                    .accessibilityIdentifier("auricula.hint.open")
                Spacer()
                Button(Loc.t("Got it")) { model.dismissAppleSoundHint() }
                    .accessibilityIdentifier("auricula.hint.ok")
            }
        }
        .padding(10)
        .background(.quinary, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityIdentifier("auricula.hint")
    }

    // MARK: Active device and volume

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: model.isDisplayOutput ? "display" : "speaker.wave.2")
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.output?.name ?? Loc.t("No output device"))
                    .font(.headline)
                    .lineLimit(1)
                Text(model.output.map { OutputTransport(rawValue: $0.transport).typeName }
                     ?? Loc.t("Other output"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var volume: some View {
        Group {
            if model.route == .notAdjustable && model.isDisplayOutput {
                HStack(spacing: 6) {
                    Image(systemName: "speaker.slash")
                        .foregroundStyle(.secondary)
                    Text(model.volumeNote ?? Loc.t("This screen does not accept volume control."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("auricula.volume.notadjustable")
            } else {
                HStack(spacing: 10) {
                    Button {
                        model.toggleMute()
                    } label: {
                        Image(systemName: model.panelMuted ? "speaker.slash.fill" : "speaker.wave.1")
                            .foregroundStyle(model.panelMuted ? Color.red : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(model.panelMuted ? Loc.t("Unmute") : Loc.t("Mute"))
                    .accessibilityIdentifier("auricula.volume.mute")
                    Slider(value: Binding(get: { model.panelVolume ?? 0 },
                                          set: { model.setPanelVolume($0) }))
                        .disabled(model.panelVolume == nil)
                        .accessibilityLabel(Loc.t("Volume"))
                        .accessibilityValue("\(Int((model.panelVolume ?? 0) * 100)) %")
                        .accessibilityIdentifier("auricula.volume.slider")
                    Image(systemName: "speaker.wave.3")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Outputs

    private var outputsSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            sectionTitle(Loc.t("Outputs"))
            ForEach(Array(model.outputs.enumerated()), id: \.element.id) { index, device in
                DeviceRow(name: device.name,
                          symbol: Self.symbol(for: device, store: model.store),
                          active: model.output?.id == device.id) {
                    model.selectOutput(device)
                }
                .accessibilityIdentifier("auricula.output.\(index)")
            }
        }
    }

    // MARK: Inputs

    private var inputsSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { inputsExpanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: inputsExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                    Text(Loc.t("Input"))
                        .font(.headline)
                    Spacer()
                    Text(model.input?.name ?? Loc.t("No input device"))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Loc.t("Input"))
            .accessibilityValue(model.input?.name ?? Loc.t("No input device"))
            .accessibilityIdentifier("auricula.inputs.header")
            if inputsExpanded {
                ForEach(Array(model.inputs.enumerated()), id: \.element.id) { index, device in
                    DeviceRow(name: device.name, symbol: "mic.fill",
                              active: model.input?.id == device.id) {
                        model.selectInput(device)
                    }
                    .accessibilityIdentifier("auricula.input.\(index)")
                }
            }
            // The contradiction is shown even with the inputs folded: the app says it, it
            // never undoes the user's choice in silence.
            if model.micConflict { conflictRow }
        }
    }

    /// The user's chosen microphone is the headset one, and the blocker is on: said here,
    /// never undone in silence.
    private var conflictRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(Loc.t("You picked the headset microphone, but the blocker that keeps it off is on."))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(Loc.t("Let the blocker act")) { model.restoreBlocker() }
                .font(.callout)
                .accessibilityIdentifier("auricula.conflict.restore")
        }
        .padding(10)
        .background(.quinary, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityIdentifier("auricula.conflict")
    }

    // MARK: Auricula controls

    private var limitedOutputs: [KnownOutput] {
        if case .limited(let known) = model.activeState { return [known] }
        return []
    }

    private var auriculaSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            if case .question(let known) = model.activeState {
                sectionTitle(Loc.t("Is this a headphone?"))
                Button(Loc.t("Mark as Headphone")) { model.answer(known.key, isHeadphone: true) }
                Button(Loc.t("Not a Headphone")) { model.answer(known.key, isHeadphone: false) }
            }
            if let limited = limitedOutputs.first {
                Toggle(Loc.t("Limiter"), isOn: Binding(
                    get: { limited.limiterEnabled },
                    set: { model.setLimiter(limited.key, $0) }))
                if limited.limiterEnabled { levelMenu(for: limited) }
                if let level = model.estimatedLevel {
                    Text(Loc.t("About %@ now", Loc.decibels(level)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if model.headsetMicPresent {
                Toggle(Loc.t("Block Headset Microphone"),
                      isOn: model.binding(\.blockHeadsetMic))
            }
            if model.route == .ddc {
                Toggle(Loc.t("Keyboard volume keys"), isOn: Binding(
                    get: { model.store.global.keyboardControlForDisplays },
                    set: { model.toggleKeyboard($0) }))
                if model.keyboardDenied {
                    Text(Loc.t("Allow Auricula in System Settings, in Privacy & Security → Accessibility, then try again."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let message = model.micMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The maximum-level menu, as in the previous versions.
    private func levelMenu(for limited: KnownOutput) -> some View {
        let target = limited.targetDB
        let title = Loc.t("Maximum Level: %@", Loc.decibels(target))
        return Menu(title) {
            ForEach(LevelMenu.groups(current: target), id: \.category) { group in
                Section(group.category.title) {
                    ForEach(group.levels, id: \.self) { level in
                        Toggle(Loc.decibels(Double(level)), isOn: Binding(
                            get: { LevelMenu.selected(target) == level },
                            set: { _ in model.setTarget(limited.key, Double(level)) }))
                    }
                }
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button(Loc.t("Sound Settings…")) {
                dismiss()
                model.openSoundSettings()
            }
                .accessibilityIdentifier("auricula.soundsettings")
            Button(Loc.t("Auricula Settings…")) {
                dismiss()
                Self.openAuriculaSettings()
            }
                .accessibilityIdentifier("auricula.settings")
            Button(Loc.t("About Auricula")) {
                dismiss()
                AboutPanel.show()
            }
                .accessibilityIdentifier("auricula.about")
            Button(Loc.t("Quit Auricula")) { AppControl.quit() }
                .keyboardShortcut("q", modifiers: .command)
                .accessibilityIdentifier("auricula.quit")
        }
    }

    /// Opens the app's own Settings window in front (the public openSettings action only
    /// exists inside a Settings scene; the panel is a MenuBarExtra window).
    static func openAuriculaSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if !NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) {
            NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.bottom, 2)
    }

    /// The SF Symbol for an output, from its transport (a built-in port shows headphones when
    /// the name says a headphone is plugged in).
    static func symbol(for device: AudioDevice, store: SettingsStore) -> String {
        let kind = OutputTransport(rawValue: device.transport)
        var s: String
        switch kind {
        case .bluetooth, .bluetoothLE:
            let known = store.output(device.key)
            s = (known?.isHeadphone ?? false) ? "headphones" : "hifispeaker.2.fill"
        case .usb: s = "cable.connector"
        case .builtIn:
            s = OutputDevicePolicy.shouldAct(name: device.name, transport: kind) ? "headphones" : "laptopcomputer"
        case .display: s = "display"
        case .virtual, .aggregate, .autoAggregate: s = "waveform"
        default: s = "hifispeaker.2.fill"
        }
        return s
    }
}

/// A device row: icon, name, and a checkmark on the active one.
private struct DeviceRow: View {
    let name: String
    let symbol: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .frame(width: 22)
                    .foregroundStyle(active ? Color.accentColor : Color.secondary)
                Text(name)
                    .lineLimit(1)
                Spacer()
                if active {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }
}

/// The kind of output in one or two words, shown under the device name.
extension OutputTransport {
    var typeName: String {
        switch self {
        case .bluetooth: return Loc.t("Bluetooth")
        case .bluetoothLE: return Loc.t("Bluetooth LE")
        case .usb: return Loc.t("USB")
        case .builtIn: return Loc.t("Built-in")
        case .display: return Loc.t("Display or HDMI")
        case .virtual, .aggregate, .autoAggregate: return Loc.t("Virtual")
        default: return Loc.t("Other output")
        }
    }
}

/// The Control Center look: a translucent rounded panel that follows light and dark mode.
struct PanelBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .menu
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// The menu bar icon follows the volume and the mute, like the system Sound icon.
struct BarIcon: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Image(systemName: model.barSymbol)
            .accessibilityLabel(Loc.t("Auricula"))
    }
}

/// The standard About panel, with the licence, the protocol credit and the project link.
@MainActor
enum AboutPanel {
    private static let repository = "https://github.com/WilliamFriconneau/auricula"

    static func show() {
        let centred = NSMutableParagraphStyle()
        centred.alignment = .center
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: centred,
        ]
        let credits = NSMutableAttributedString(
            string: Loc.t("Licence: %@", "GPL-3.0-or-later") + "\n"
                + Loc.t("Earbuds protocol: %@", "AirReps Studio (MIT)") + "\n",
            attributes: base)
        var link = base
        link[.link] = URL(string: repository)
        credits.append(NSAttributedString(string: Loc.t("Source code on GitHub"), attributes: link))
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: credits,
            .applicationVersion: AuriculaInfo.version,
            NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "",
        ])
    }
}
