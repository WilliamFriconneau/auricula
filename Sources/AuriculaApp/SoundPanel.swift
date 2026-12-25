// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
import AuriculaCore

/// The menu bar panel, laid out like the macOS Sound module: title, volume slider, "Output"
/// with round badges, "Show More", then "System Sound Settings…". The active output opens the
/// settings of that device, only when it has some.
public struct SoundPanel: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var moreExpanded = false
    @State private var deviceExpanded = false

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !model.store.global.appleSoundHintShown { hint }
            Text(Loc.t("Sound")).font(.headline)
                .padding(.top, -2).padding(.bottom, 3)
            volume
            // Gaps around the separators as measured on Apple's Sound module.
            Divider().padding(.top, 4).padding(.bottom, 3.5)
            outputsSection
            if model.micConflict { conflictRow }
            Divider().padding(.top, 2.5).padding(.bottom, 2)
            moreSection
            // Apple's separator above the settings rows runs almost to the edges of the panel.
            Divider().padding(.horizontal, -8)
            SettingsButton { MenuRowLabel(Loc.t("Auricula Settings…")) }
                .buttonStyle(.plain)
                .keyboardShortcut(",", modifiers: .command)
                .accessibilityIdentifier("auricula.settings")
            Button {
                dismiss()
                model.openSoundSettings()
            } label: { MenuRowLabel(Loc.t("System Sound Settings…")) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("auricula.soundsettings")
        }
        .padding(14)
        .frame(width: 308)
        .fixedSize(horizontal: false, vertical: true)
        .background(PanelWindowFit())
        .background(PanelBackground())
        .tint(AuriculaAccent.color)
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
            Text(hintSteps)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Text(Loc.t("Auricula does not list AirPlay destinations such as an Apple TV: with Apple’s button hidden, you can no longer pick them from the menu bar."))
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            // Stacked in every language: the French labels do not fit side by side.
            VStack(alignment: .leading, spacing: 6) {
                hintOpenButton
                hintDoneButton
            }
        }
        .padding(10)
        .background(.quinary, in: RoundedRectangle(cornerRadius: 8))
        // A group of its own: the two buttons keep their identifiers instead of the card's.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("auricula.hint")
        .padding(.bottom, 6)
    }

    /// macOS 26 moved these settings from Control Center to the Menu Bar pane.
    private var hintSteps: String {
        if #available(macOS 26, *) {
            return Loc.t("In System Settings, open Menu Bar and remove “Sound” from the menu bar. Auricula then plays that role.")
        }
        return Loc.t("In System Settings, open Control Center and set “Sound” in the menu bar to “Don’t show in menu bar”. Auricula then plays that role.")
    }

    private var hintOpenButton: some View {
        Button(Loc.t("Open System Settings")) {
            dismiss()
            model.openControlCenterSettings()
        }
        .fixedSize()
        .accessibilityIdentifier("auricula.hint.open")
    }

    private var hintDoneButton: some View {
        Button(Loc.t("Got it")) { model.dismissAppleSoundHint() }
            .fixedSize()
            .accessibilityIdentifier("auricula.hint.ok")
    }

    // MARK: Volume

    private var volume: some View {
        Group {
            if model.route == .notAdjustable && model.isDisplayOutput {
                HStack(spacing: 6) {
                    Image(systemName: "speaker.slash")
                        .foregroundStyle(.secondary)
                    Text(model.volumeNote ?? Loc.t("This screen does not accept volume control. Use the screen’s buttons."))
                        .font(.callout)
                        .foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("auricula.volume.notadjustable")
            } else {
                HStack(spacing: 10) {
                    Button {
                        model.toggleMute()
                    } label: {
                        Image(systemName: model.panelMuted ? "speaker.slash.fill" : "speaker.fill")
                            .foregroundStyle(model.panelMuted ? Color.red : Color.secondary)
                            // A larger target for the mouse, without moving anything.
                            .padding(4).contentShape(Rectangle()).padding(-4)
                    }
                    .buttonStyle(.plain)
                    .disabled(model.route == .ddc && !model.ddcMuteSupported)
                    .accessibilityLabel(model.panelMuted ? Loc.t("Unmute") : Loc.t("Mute"))
                    .help(model.panelMuted ? Loc.t("Unmute") : Loc.t("Mute"))
                    .accessibilityIdentifier("auricula.volume.mute")
                    Slider(value: Binding(get: { model.panelVolume ?? 0 },
                                          set: { model.setPanelVolume($0) }),
                           onEditingChanged: { editing in if !editing { model.playVolumeFeedback() } })
                        .disabled(model.panelVolume == nil)
                        .accessibilityLabel(Loc.t("Volume"))
                        .accessibilityValue(Loc.percent(Int((model.panelVolume ?? 0) * 100)))
                        .accessibilityIdentifier("auricula.volume.slider")
                    Image(systemName: "speaker.wave.3.fill")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Outputs

    private var outputsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle(Loc.t("Output"))
                .padding(.bottom, 1)
            ForEach(Array(model.outputs.enumerated()), id: \.element.id) { index, device in
                let active = model.output?.id == device.id
                HStack(spacing: 4) {
                    DeviceRow(name: device.name,
                              symbol: Self.symbol(for: device, store: model.store),
                              active: active) {
                        deviceExpanded = false
                        model.selectOutput(device)
                    }
                    .accessibilityIdentifier("auricula.output.\(index)")
                    if active && hasDeviceSettings {
                        Button {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) { deviceExpanded.toggle() }
                        } label: {
                            Image(systemName: deviceExpanded ? "chevron.down" : "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 26, alignment: .trailing)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(Loc.t("Device settings"))
                        .accessibilityLabel(Loc.t("Device settings"))
                        .accessibilityIdentifier("auricula.device.disclosure")
                    }
                }
                outputDetail(device)
                    .padding(.leading, 34)
                if active && deviceExpanded && hasDeviceSettings {
                    deviceSettings
                        .padding(.leading, 34)
                        .accessibilityIdentifier("auricula.device.settings")
                }
            }
            if case .question(let known) = model.activeState, let other = model.sameHeadphone(as: known.key) {
                SameHeadphoneQuestion(model: model, key: known.key, other: other)
            } else if case .question(let known) = model.activeState {
                sectionTitle(Loc.t("Is this a headphone?"))
                Button(Loc.t("Mark as Headphone")) { model.answer(known.key, isHeadphone: true) }
                Button(Loc.t("Not a Headphone")) { model.answer(known.key, isHeadphone: false) }
            } else if case .limited(let known) = model.activeState, model.store.proposesThresholdTest(known.key) {
                thresholdOffer(known)
            }
        }
    }

    /// Under each output: its type, the batteries Auricula reads itself, its limit and the switch.
    private func outputDetail(_ device: AudioDevice) -> some View {
        let known = model.store.output(device.key)
        let limit = OutputRowLimit.of(known, volumeSettable: model.volumeIsSettable(device.key),
                                      applied: model.limiterWarning(for: device.key) == nil)
        var parts: [String] = []
        if let type = typeName(OutputTransport(rawValue: device.transport)) { parts.append(type) }
        if matchesEarbuds(device), let battery = batteryText { parts.append(battery) }
        if let text = limitText(limit) { parts.append(text) }
        return HStack(alignment: .top, spacing: 6) {
            caption(parts.joined(separator: " · "))
                .frame(maxWidth: .infinity, alignment: .leading)
            if let known, let isOn = limit.isOn {
                Toggle(Loc.t("Limit volume of %@", device.name), isOn: Binding(
                    get: { isOn },
                    set: { value in
                        if known.isHeadphone && known.canBeHeadphone {
                            model.setLimiter(known.key, value)
                        } else {
                            model.setSpeakerLimit(known.key, value)
                        }
                    }))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
            }
        }
        .accessibilityIdentifier("auricula.output.detail")
    }

    /// The type of connection; nothing when macOS does not tell it. No codec: no public way to read it.
    private func typeName(_ kind: OutputTransport) -> String? {
        switch kind {
        case .builtIn: return Loc.t("Built-in")
        case .usb: return "USB"
        case .fireWire: return "FireWire"
        case .bluetooth, .bluetoothLE: return "Bluetooth"
        case .display: return Loc.t("Screen")
        case .network: return Loc.t("Network")
        case .virtual: return Loc.t("Virtual")
        case .aggregate, .autoAggregate: return Loc.t("Aggregate")
        case .unknown: return nil
        }
    }

    private func limitText(_ limit: OutputRowLimit) -> String? {
        switch limit {
        case .unknown: return nil
        case .impossible(let screen):
            return screen ? Loc.t("No limit on a screen") : Loc.t("Limit not possible")
        case .off: return Loc.t("Not limited")
        case .headphone(let target): return Loc.t("Limited to about %@", Loc.decibels(target))
        case .speaker(let percent): return Loc.t("Limited to %@", Loc.percent(percent))
        case .notApplied: return Loc.t("Limit not applied")
        }
    }

    // MARK: Quick level test

    /// Proposed once for a headphone nobody has measured: the quick level test, never mandatory,
    /// and always reachable again in the Outputs pane.
    private func thresholdOffer(_ known: KnownOutput) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "waveform").foregroundStyle(.tint)
                Text(Loc.t("Set up this headphone")).font(.headline)
            }
            Text(Loc.t("Auricula plays very soft beeps and sets this headphone’s level from what you hear. Not a hearing test."))
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            // Stacked in every language: the French labels do not fit side by side.
            VStack(alignment: .leading, spacing: 6) {
                SettingsButton(before: { model.requestThresholdTest(known.key) }) {
                    Text(Loc.t("Start the test…"))
                }
                .fixedSize()
                .accessibilityIdentifier("auricula.threshold.start")
                Button(Loc.t("Later")) { model.declineThresholdTest(known.key) }
                    .fixedSize()
                    .accessibilityIdentifier("auricula.threshold.later")
            }
        }
        .padding(10)
        .background(.quinary, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityIdentifier("auricula.threshold.offer")
        .padding(.top, 6)
    }

    // MARK: Settings of the active device

    private var limited: KnownOutput? {
        if case .limited(let known) = model.activeState { return known }
        return nil
    }

    /// The active output when it takes a speaker maximum.
    private var speaker: KnownOutput? {
        guard !model.isDisplayOutput, let known = model.activeKnown, known.canTakeSpeakerLimit else { return nil }
        return known
    }

    /// True when the earbuds Auricula talks to are the active output.
    private var isEarbuds: Bool { model.output.map(matchesEarbuds) ?? false }

    private func matchesEarbuds(_ device: AudioDevice) -> Bool {
        guard model.headphones.kind != .none,
              let name = model.headphones.deviceName else { return false }
        let a = device.name.lowercased(), b = name.lowercased()
        return a.contains(b) || b.contains(a)
    }

    /// Never an empty submenu: the chevron only shows when at least one control exists.
    private var hasDeviceSettings: Bool { model.route == .ddc || limited != nil || speaker != nil || isEarbuds }

    private var deviceSettings: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.route == .ddc {
                if model.ddcMuteSupported {
                    Toggle(Loc.t("Mute"), isOn: Binding(get: { model.panelMuted },
                                                        set: { model.setPanelMuted($0) }))
                }
                Toggle(Loc.t("Keyboard volume keys"), isOn: Binding(
                    get: { model.store.global.keyboardControlForDisplays },
                    set: { model.toggleKeyboard($0) }))
                if model.keyboardDenied {
                    caption(Loc.t("Allow Auricula in System Settings, in Privacy & Security → Accessibility, then try again."))
                    Button(Loc.t("Open Settings…")) { Permissions.allow(.accessibility) }
                }
            }
            if let limited {
                Toggle(Loc.t("Limiter"), isOn: Binding(
                    get: { limited.limiterEnabled },
                    set: { model.setLimiter(limited.key, $0) }))
                if let warning = model.limiterWarning(for: limited.key) {
                    caption(warning)
                } else {
                    caption(Loc.t("Turns the headphone down to aim for the chosen level."))
                }
                if limited.limiterEnabled {
                    levelMenu(for: limited)
                    caption(Loc.t("Estimate, not a measurement: it does not guarantee your hearing is protected."))
                }
                if model.headsetMicPresent {
                    Toggle(Loc.t("Block Headset Microphone"), isOn: model.binding(\.blockHeadsetMic))
                }
                if let message = model.micMessage { caption(message) }
            }
            if let speaker {
                speakerSettings(speaker)
            }
            if isEarbuds {
                if let battery = batteryText { caption(battery) }
                SettingsButton(before: {
                    UserDefaults.standard.set(SettingsTab.casques.rawValue, forKey: "settings.pane")
                }) { Text(Loc.t("Earbud Settings…")) }
                .accessibilityIdentifier("auricula.device.earbuds")
            }
        }
    }

    @ViewBuilder private func speakerSettings(_ speaker: KnownOutput) -> some View {
        if model.volumeIsSettable(speaker.key) {
            Toggle(Loc.t("Limit volume"), isOn: Binding(
                get: { speaker.speakerLimitOn == true },
                set: { model.setSpeakerLimit(speaker.key, $0) }))
                .accessibilityIdentifier("auricula.speaker.limit")
            if speaker.isSpeakerLimited {
                Menu(Loc.t("Maximum volume: %@", Loc.percent(speaker.speakerPercent))) {
                    ForEach(Array(stride(from: 10, through: 100, by: 10)), id: \.self) { percent in
                        Toggle(Loc.percent(percent), isOn: Binding(
                            get: { speaker.speakerPercent == percent },
                            set: { _ in model.setSpeakerPercent(speaker.key, percent) }))
                    }
                }
                .accessibilityIdentifier("auricula.speaker.menu")
                if let warning = model.limiterWarning(for: speaker.key) { caption(warning) }
            }
        } else {
            caption(Loc.t("The Mac cannot set this output’s volume: no limit is possible."))
        }
    }

    private var batteryText: String? {
        var parts: [String] = []
        if let battery = model.headphones.race?.battery {
            if let l = battery.left { parts.append(Loc.t("Left %@", Loc.percent(Int(l.percent)))) }
            if let r = battery.right { parts.append(Loc.t("Right %@", Loc.percent(Int(r.percent)))) }
            if let c = battery.caseLevel { parts.append(Loc.t("Case %@", Loc.percent(Int(c.percent)))) }
        } else {
            for entry in model.headphones.nothing?.battery ?? [] {
                let value = Loc.percent(Int(entry.percent))
                switch entry.part {
                case .left?: parts.append(Loc.t("Left %@", value))
                case .right?: parts.append(Loc.t("Right %@", value))
                case .caseBox?: parts.append(Loc.t("Case %@", value))
                default: parts.append(value)
                }
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Show More

    private var moreSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) { moreExpanded.toggle() }
            } label: {
                HStack {
                    // The label says what the click will do: "Show Less" once the inputs are out,
                    // and the arrow points the way that click moves the panel.
                    Text(moreExpanded ? Loc.t("Show Less") : Loc.t("Show More"))
                    Spacer()
                    Image(systemName: moreExpanded ? "chevron.up" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(Color.primary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("auricula.more")
            if moreExpanded {
                sectionTitle(Loc.t("Input"))
                ForEach(Array(model.inputs.enumerated()), id: \.element.id) { index, device in
                    DeviceRow(name: device.name, symbol: "mic.fill",
                              active: model.input?.id == device.id) {
                        model.selectInput(device)
                    }
                    .accessibilityIdentifier("auricula.input.\(index)")
                }
                Divider()
                Button {
                    dismiss()
                    AboutPanel.show()
                } label: { MenuRowLabel(Loc.t("About Auricula")) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("auricula.about")
                Button { AppControl.quit() } label: { MenuRowLabel(Loc.t("Quit Auricula")) }
                    .buttonStyle(.plain)
                    .keyboardShortcut("q", modifiers: .command)
                    .accessibilityIdentifier("auricula.quit")
            }
        }
    }

    /// The user's chosen microphone is the headset one, and the blocker is on: said here,
    /// never undone in silence.
    private var conflictRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(Loc.t("You picked the headset microphone, so it stays in use despite blocking."))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(Loc.t("Use another microphone")) { model.restoreBlocker() }
                .font(.callout)
                .accessibilityIdentifier("auricula.conflict.restore")
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quinary, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityIdentifier("auricula.conflict")
    }

    /// The maximum-level menu, as in the previous versions.
    private func levelMenu(for limited: KnownOutput) -> some View {
        let target = limited.targetDB
        let title = Loc.t("Maximum Level: about %@", Loc.decibels(target))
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
        .accessibilityIdentifier("auricula.level.menu")
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.primary)
    }

    /// The SF Symbol for an output, from its transport (a built-in port shows headphones when
    /// the name says a headphone is plugged in).
    static func symbol(for device: AudioDevice, store: SettingsStore) -> String {
        let kind = OutputTransport(rawValue: device.transport)
        if let own = BarIconPolicy.deviceSymbol(name: device.name, transport: kind,
                                                isHeadphone: store.output(device.key)?.isHeadphone ?? false) {
            return own
        }
        let s: String
        switch kind {
        case .usb: s = "cable.connector"
        case .builtIn: s = "laptopcomputer"
        case .display: s = "display"
        case .virtual, .aggregate, .autoAggregate: s = "waveform"
        default: s = "hifispeaker.2.fill"
        }
        return s
    }
}

/// A device row as in the Sound module: a round badge, filled with the accent colour for
/// the active device, then the name. No checkmark.
private struct DeviceRow: View {
    let name: String
    let symbol: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(active ? AnyShapeStyle(AuriculaAccent.color) : AnyShapeStyle(.quaternary))
                    Image(systemName: symbol)
                        .font(.system(size: 12))
                        .foregroundStyle(active ? Color.white : Color.secondary)
                }
                .frame(width: 26, height: 26)
                Text(name)
                    .lineLimit(1)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }
}

/// A full-width text line that behaves like a menu item.
private struct MenuRowLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack {
            Text(text)
            Spacer()
        }
        .contentShape(Rectangle())
    }
}

/// The panel's background. From macOS 26 the menu bar window already draws the system's glass, so
/// nothing is painted over it; before that, the translucent menu material.
struct PanelBackground: View {
    var body: some View {
        if #available(macOS 26, *) {
            // macOS 26 draws menu bar extras almost transparent, so the desktop shows through and
            // the labels lose their contrast. A nearly opaque surface, built from a system colour
            // so it follows light and dark, keeps the text readable.
            Color(nsColor: .windowBackgroundColor).opacity(0.97)
        } else {
            MenuMaterialBackground()
        }
    }
}

private struct MenuMaterialBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .menu
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// The menu bar icon follows the output, the volume and the mute.
public struct BarIcon: View {
    @ObservedObject var model: AppModel

    public init(model: AppModel) { self.model = model }

    public var body: some View {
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

/// Opens the app's own Settings window in front, then closes the panel. From macOS 14 the
/// system only honors the openSettings action; macOS 13 has the AppKit selector.
private struct SettingsButton<Content: View>: View {
    var before: () -> Void = {}
    @ViewBuilder let label: () -> Content

    var body: some View {
        if #available(macOS 14, *) {
            ModernSettingsButton(before: before, label: label)
        } else {
            LegacySettingsButton(before: before, label: label)
        }
    }
}

@available(macOS 14, *)
private struct ModernSettingsButton<Content: View>: View {
    let before: () -> Void
    @ViewBuilder let label: () -> Content
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button {
            before()
            NSApp.activate(ignoringOtherApps: true)
            openSettings()
            dismiss()
        } label: { label() }
    }
}

private struct LegacySettingsButton<Content: View>: View {
    let before: () -> Void
    @ViewBuilder let label: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button {
            before()
            dismiss()
            NSApp.activate(ignoringOtherApps: true)
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        } label: { label() }
    }
}
