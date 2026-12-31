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
        panel
            // The app's own switch, in all three states (see AuriculaSwitchStyle).
            .toggleStyle(.auricula)
    }

    private var panel: some View {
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
            // Every separator of the panel has the same width.
            Divider()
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
            // Quitting stays one click away, outside the fold: someone who does not know ⌘Q must
            // never have to look for how to close the app.
            Divider()
            Button { AppControl.quit() } label: { MenuRowLabel(Loc.t("Quit Auricula")) }
                .buttonStyle(.plain)
                .keyboardShortcut("q", modifiers: .command)
                .accessibilityIdentifier("auricula.quit")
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
                Text(Loc.t("Replace Apple’s Sound button"))
                    .font(.headline)
            }
            // A note, one size below its label, as in the Settings panes: the panel keeps the same
            // scale, so a line that explains is never drawn at the size of a value.
            Text(hintSteps)
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
            Text(Loc.t("Auricula does not list AirPlay destinations such as an Apple TV: with Apple’s button hidden, you can no longer pick them from the menu bar."))
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
            // Stacked in every language: the French labels do not fit side by side.
            VStack(alignment: .leading, spacing: 6) {
                hintOpenButton
                hintDoneButton
            }
            .tint(AuriculaAccent.hintButton)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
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
                        .font(.footnote)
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
            outputsHeader
                .padding(.bottom, 1)
            // Each output is a two-line row, as in macOS lists: the line sits right under its name,
            // and the gap between two outputs is clearly larger than the gap inside one.
            ForEach(Array(model.outputs.enumerated()), id: \.element.id) { index, device in
                let active = model.output?.id == device.id
                outputRow(device, index: index, active: active)
                    .padding(.bottom, 4)
                if active && deviceExpanded && hasDeviceSettings {
                    deviceSettings
                        .padding(.leading, 34)
                        .accessibilityIdentifier("auricula.device.settings")
                }
                // The quick level test belongs to its own output: under any other row, it would
                // read as that device's.
                if active, case .limited(let known) = model.activeState,
                   model.store.proposesThresholdTest(known.key) {
                    thresholdOffer(HeadphoneSetupState.of(known, limit: limit(of: device)), known: known)
                        .padding(.bottom, 4)
                }
            }
            if case .question(let known) = model.activeState, let other = model.sameHeadphone(as: known.key) {
                SameHeadphoneQuestion(model: model, key: known.key, other: other)
            } else if case .question(let known) = model.activeState {
                sectionTitle(Loc.t("Is this a headphone?"))
                Button(Loc.t("Mark as Headphone")) { model.answer(known.key, isHeadphone: true) }
                Button(Loc.t("Not a Headphone")) { model.answer(known.key, isHeadphone: false) }
            }
        }
    }

    /// "Output" over the names and, once, what the switches below do.
    private var outputsHeader: some View {
        let hasSwitch = model.outputs.contains { limit(of: $0).isOn != nil }
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            sectionTitle(Loc.t("Output"))
            Spacer(minLength: 8)
            if hasSwitch {
                Text(Loc.t("Limit volume"))
                    .font(.footnote)
                    .foregroundStyle(Color.primary)
                // Ends where the switches end, left of the chevron column.
                if hasDeviceSettings { Color.clear.frame(width: 22, height: 1) }
            }
        }
    }

    private func limit(of device: AudioDevice) -> OutputRowLimit {
        OutputRowLimit.of(model.store.output(device.key),
                          volumeSettable: model.volumeIsSettable(device.key),
                          applied: model.limiterWarning(for: device.key) == nil)
    }

    /// The row of one output: badge, name with its line under it, limit switch and, for the
    /// active one, the chevron of its settings. All centred on the two-line block.
    private func outputRow(_ device: AudioDevice, index: Int, active: Bool) -> some View {
        let known = model.store.output(device.key)
        let limit = limit(of: device)
        var parts: [String] = []
        if let type = typeName(OutputTransport(rawValue: device.transport)) { parts.append(type) }
        if matchesEarbuds(device) { parts.append(contentsOf: batteryParts) }
        if let text = limitText(limit) { parts.append(text) }
        return HStack(spacing: 6) {
            DeviceRow(name: device.name,
                      symbol: Self.symbol(for: device, store: model.store),
                      active: active,
                      detail: parts) {
                deviceExpanded = false
                model.selectOutput(device)
            }
            .accessibilityIdentifier("auricula.output.\(index)")
            if let known, let isOn = limit.isOn {
                let spoken = Loc.t("Limit volume of %@", device.name)
                Toggle(spoken, isOn: Binding(
                    get: { isOn },
                    set: { value in
                        if known.isHeadphone && known.canBeHeadphone {
                            model.setLimiter(known.key, value)
                        } else {
                            model.setSpeakerLimit(known.key, value)
                        }
                    }))
                    .toggleStyle(.auricula(spokenLabel: spoken))
                    .accessibilityIdentifier("auricula.output.detail")
            }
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
            } else if hasDeviceSettings {
                // Keeps the switches of all outputs in one column.
                Color.clear.frame(width: 22, height: 1)
            }
        }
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
        case .off: return Loc.t("Volume not limited")
        case .headphone(let target): return Loc.t("Volume limited to about %@", Loc.decibels(target))
        case .speaker(let percent): return Loc.t("Volume limited to %@", Loc.percent(percent))
        case .notApplied: return Loc.t("Limit not applied")
        }
    }

    // MARK: Quick level test

    /// Proposed once for a headphone nobody has measured: one line under the output, its state
    /// and a button big enough to hit. Never mandatory: the switch above still works, nothing
    /// opens by itself, and the line goes away once a test has been recorded. Turning it down
    /// happens in the sheet ("Later"), and the test stays reachable in the Outputs pane.
    private func thresholdOffer(_ state: HeadphoneSetupState, known: KnownOutput) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(setupText(state))
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
                // The secondary colour is too faint for small text on the panel.
                .foregroundStyle(Color.primary)
            SettingsButton(before: { model.requestThresholdTest(known.key) }) {
                Text(Loc.t("Set up"))
            }
            // Leading: the button starts where the line above it starts.
            .frame(minWidth: 96, minHeight: 44, alignment: .leading)
            .accessibilityIdentifier("auricula.threshold.start")
        }
        .padding(.leading, 34)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("auricula.threshold.offer")
    }

    private func setupText(_ state: HeadphoneSetupState) -> String {
        switch state {
        case .notSetUp: return Loc.t("Not set up yet")
        case .defaultEstimate: return Loc.t("Default estimate: level test not done yet")
        case .testNotDone: return Loc.t("Level test not done yet")
        }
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
                if !batteryParts.isEmpty {
                    LegendText(parts: batteryParts)
                        .font(.footnote)
                        .foregroundStyle(Color.primary)
                }
                SettingsButton(before: {
                    UserDefaults.standard.set(SettingsTab.outputs.rawValue, forKey: "settings.pane")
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

    /// "Right 80%", "Case 40%", one part per value.
    private var batteryParts: [String] {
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
        return parts
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Color.primary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Show More

    private var moreSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) { moreExpanded.toggle() }
            } label: {
                HStack {
                    // The label says what the click will do: "Show Less" once the inputs are out.
                    // The chevron keeps macOS's pair for a disclosure: to the right while closed,
                    // down once open, as the panel did before the arrow was pointed upwards.
                    Text(moreExpanded ? Loc.t("Show Less") : Loc.t("Show More"))
                    Spacer()
                    Image(systemName: moreExpanded ? "chevron.down" : "chevron.right")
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
    var detail: [String] = []
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(active ? AnyShapeStyle(AuriculaAccent.color) : AnyShapeStyle(.quaternary))
                    Image(systemName: symbol)
                        .font(.system(size: 12))  // a glyph in a 26-point circle, not text
                        .foregroundStyle(active ? Color.white : Color.secondary)
                }
                .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 0) {
                    // Read in full: a long name takes a second line rather than losing its end.
                    Text(name)
                        .fixedSize(horizontal: false, vertical: true)
                    if !detail.isEmpty {
                        LegendText(parts: detail)
                            .font(.footnote)
                            .foregroundStyle(Color.primary)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(detail.joined(separator: Loc.separator))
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
        Image(nsImage: Self.fixedImage(symbol: model.barSymbol))
            .accessibilityLabel(Loc.t(model.barSpeech))
    }

    /// Draws the symbol in a fixed-width transparent canvas: the status item takes the canvas size,
    /// so the item keeps the same width for every output symbol and every volume level.
    static func fixedImage(symbol: String) -> NSImage {
        let width = CGFloat(BarIconPolicy.slotWidth)
        let height: CGFloat = 18
        let configuration = NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        let canvas = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            if let glyph {
                let size = glyph.size
                let scale = min(1, min((width - 2) / max(size.width, 1),
                                       (height - 2) / max(size.height, 1)))
                let drawn = NSSize(width: size.width * scale, height: size.height * scale)
                let rect = NSRect(x: (width - drawn.width) / 2, y: (height - drawn.height) / 2,
                                  width: drawn.width, height: drawn.height)
                glyph.draw(in: rect)
            }
            return true
        }
        canvas.isTemplate = true
        return canvas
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
            // The system's own size for this style, so the About panel follows the text size the
            // person chose instead of pinning eleven points for ever.
            .font: NSFont.preferredFont(forTextStyle: .footnote),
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
