// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import CoreAudio
import Foundation
import AuriculaCore

// The sound-panel side of the model: how the volume of the active output is read and set,
// how a display picks its control route (DDC/CI, a volume macOS can set, or a software
// gain), how the inputs are chosen, and the keyboard keys. AppModel.swift holds the
// published state; this file holds the behaviour.
extension AppModel {

    // MARK: Routes

    var isDisplayOutput: Bool { output.map { OutputTransport(rawValue: $0.transport) == .display } ?? false }

    /// True when the active output's volume is the system one (built-in, USB, Bluetooth, or a
    /// display whose volume macOS can set): the slider writes CoreAudio's volume directly.
    var usesSystemVolume: Bool { !isDisplayOutput || route == .coreAudio }

    /// Re-reads what the panel shows for the active output. Cheap for a normal output; a
    /// display is probed in the background, because a DDC/CI exchange takes a few hundred
    /// milliseconds and must never touch the main thread.
    func refreshVolumeState() {
        guard live else { return }
        bindVolumeListeners()
        guard let device = output else {
            route = .coreAudio; volumeNote = nil; panelVolume = nil; return
        }
        if isDisplayOutput {
            resolveDisplayRoute(for: device)
        } else {
            route = .coreAudio
            volumeNote = nil
            stopSoftwareVolume()
            panelVolume = CA.volumeScalar(device.id).map { Double($0) }
            panelMuted = CA.muted(device.id) ?? false
        }
    }

    /// Looks for the screen behind a display output, asks it for its volume, then picks the
    /// route (see DisplayVolumePolicy). A screen already verified is not asked again for
    /// 20 seconds.
    private func resolveDisplayRoute(for device: AudioDevice) {
        if Date().timeIntervalSince(lastDisplayProbe) < 20, let reply = cachedDisplayReply(device.uid) {
            finishDisplayRoute(device: device, reply: reply.reply, mute: reply.mute,
                               coreAudioSettable: CA.volumeIsSettable(device.id))
            return
        }
        let uid = device.uid
        let name = device.name
        ddcWorkQueue.async { [weak self] in
            let displays = DisplayRegistry.onlineDisplays()
            var controller: RealDDCVolume?
            var reply: DDC.Reply?
            var muteReply: DDC.Reply?
            if let matched = AppModel.matchDisplay(audioName: name, displays: displays) {
                let c = RealDDCVolume(display: matched)
                reply = c.readVolume()
                if case .value = reply { controller = c; muteReply = c.readMute() }
            }
            let settable = CA.volumeIsSettable(device.id)
            DispatchQueue.main.async {
                guard let self, self.output?.uid == uid else { return }
                self.lastDisplayProbe = Date()
                self.cacheDisplayReply(uid, .init(reply: reply, mute: muteReply, controller: controller))
                self.finishDisplayRoute(device: device, reply: reply, mute: muteReply,
                                         coreAudioSettable: settable)
            }
        }
    }

    private func finishDisplayRoute(device: AudioDevice, reply: DDC.Reply?, mute: DDC.Reply?,
                                    coreAudioSettable: Bool) {
        if case .value(_, let max)? = reply, max > 0, let cached = displayCache[device.uid],
           let controller = cached.controller {
            ddcByOutput[device.uid] = controller
            ddcMaximum = max
            route = DisplayVolumePolicy.route(ddcResponds: true, coreAudioVolumeSettable: coreAudioSettable,
                                               softwareGainAvailable: softwareGainAvailable)
            panelVolume = DDC.normalizedVolume(current: cachedReplyValue(reply), maximum: max)
            if case .value(let m, _)? = mute { panelMuted = m != 0 }
        } else if coreAudioSettable {
            route = .coreAudio
            panelVolume = CA.volumeScalar(device.id).map { Double($0) }
        } else if softwareGainAvailable {
            route = .software
            startSoftwareVolume(for: device)
        } else {
            route = .notAdjustable
            panelVolume = nil
            volumeNote = Loc.t("This screen has no volume control Auricula can use.")
        }
        updateKeyboard()
    }

    var softwareGainAvailable: Bool {
        if #available(macOS 14.2, *) { return true }
        return false
    }

    private func cachedReplyValue(_ reply: DDC.Reply?) -> UInt16 {
        if case .value(let current, _)? = reply { return current }
        return 0
    }

    // MARK: Volume

    /// The panel slider moved: apply at once (the write itself is coalesced for DDC screens).
    func setPanelVolume(_ v: Double) {
        panelVolume = v
        guard let device = output else { return }
        if isDisplayOutput {
            switch route {
            case .ddc: scheduleDDCWrite(DDC.rawVolume(v, maximum: ddcMaximum), device: device)
            case .coreAudio: CA.setVolumeScalar(device.id, Float32(v))
            case .software:
                if #available(macOS 14.2, *), let t = tapVolume as? TapVolume { t.shared.gain = Float(v) }
            case .notAdjustable: break
            }
        } else if live {
            CA.setVolumeScalar(device.id, Float32(v))
        } else if let ddc = ddcByOutput[device.uid] {
            _ = ddc.writeVolume(DDC.rawVolume(v, maximum: ddcMaximum))
        }
    }

    func setPanelMuted(_ on: Bool) {
        panelMuted = on
        guard let device = output else { return }
        if isDisplayOutput {
            switch route {
            case .ddc:
                if let ddc = ddcByOutput[device.uid] {
                    ddcWorkQueue.async { _ = ddc.writeMute(on) }
                }
            case .coreAudio: _ = CA.setMuted(device.id, on)
            case .software:
                if #available(macOS 14.2, *), let t = tapVolume as? TapVolume { t.shared.muted = on ? 1 : 0 }
            case .notAdjustable: break
            }
        } else if live {
            _ = CA.setMuted(device.id, on)
        } else if let ddc = ddcByOutput[device.uid] {
            _ = ddc.writeMute(on)
        }
    }

    func toggleMute() { setPanelMuted(!panelMuted) }

    /// DDC writes go through a monitor's slow bus: keep at most one write per 120 ms and a
    /// single trailing write, so a dragged slider does not queue up seconds of commands.
    private func scheduleDDCWrite(_ raw: UInt16, device: AudioDevice) {
        guard let ddc = ddcByOutput[device.uid] else { return }
        let since = Date().timeIntervalSince(lastDDCWriteAt)
        if since >= 0.12 {
            lastDDCWriteAt = Date()
            ddcWorkQueue.async { _ = ddc.writeVolume(raw) }
        } else if pendingDDCWrite == nil {
            pendingDDCWrite = raw
            DispatchQueue.main.asyncAfter(deadline: .now() + (0.12 - since)) { [weak self] in
                guard let self, let raw = self.pendingDDCWrite, let device = self.output else {
                    self?.pendingDDCWrite = nil; return
                }
                self.pendingDDCWrite = nil
                self.scheduleDDCWrite(raw, device: device)
            }
        } else {
            pendingDDCWrite = raw
        }
    }

    /// The panel just opened: read the screen's own volume again, the only moment the DDC bus
    /// is read outside a device change.
    func panelOpened() {
        guard live, isDisplayOutput, route == .ddc, let device = output,
              let ddc = ddcByOutput[device.uid] else { return }
        ddcWorkQueue.async { [weak self] in
            let reply = ddc.readVolume()
            DispatchQueue.main.async {
                guard let self, case .value(let current, let max) = reply, max > 0 else { return }
                self.ddcMaximum = max
                self.panelVolume = DDC.normalizedVolume(current: current, maximum: max)
            }
        }
    }

    // MARK: Software volume (a screen no hardware control answers)

    private func startSoftwareVolume(for device: AudioDevice) {
        guard #available(macOS 14.2, *) else {
            route = .notAdjustable
            panelVolume = nil
            volumeNote = Loc.t("This screen has no volume control Auricula can use (macOS %@ or later is needed).", "14.2")
            return
        }
        let t = (tapVolume as? TapVolume) ?? TapVolume()
        tapVolume = t
        do {
            try t.start(outputUID: device.uid)
            panelVolume = 1
            t.shared.gain = 1
            // Safety: if other apps play but nothing comes through the tap, the recording
            // permission was probably refused; do not leave the user muted.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                guard let self, self.route == .software, let tap = self.tapVolume as? TapVolume,
                      tap.shared.inputPeak == 0, otherProcessIsPlaying() else { return }
                tap.stop(); self.tapVolume = nil
                self.route = .notAdjustable
                self.panelVolume = nil
                self.volumeNote = Loc.t("Software volume needs the system audio recording permission.")
            }
        } catch {
            t.stop(); tapVolume = nil
            route = .notAdjustable
            panelVolume = nil
            volumeNote = Loc.t("Software volume needs the system audio recording permission.")
        }
    }

    func stopSoftwareVolume() {
        if #available(macOS 14.2, *) { (tapVolume as? TapVolume)?.stop() }
        tapVolume = nil
    }

    // MARK: System volume changes (icon and slider follow them)

    func bindVolumeListeners() {
        guard live else { return }
        guard output?.id != boundVolumeDeviceID else { return }
        boundVolumeDeviceID = output?.id
        volumeListeners.removeAll()
        guard let id = output?.id else { return }
        let h: () -> Void = { [weak self] in self?.readSystemVolume() }
        volumeListeners = [
            CA.Listener(id, CA.address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput), h),
            CA.Listener(id, CA.address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput), h),
        ].compactMap { $0 }
    }

    private func readSystemVolume() {
        guard live, let device = output else { return }
        if isDisplayOutput {
            switch route {
            case .coreAudio: panelVolume = CA.volumeScalar(device.id).map { Double($0) }
            default: break
            }
        } else {
            panelVolume = CA.volumeScalar(device.id).map { Double($0) }
            panelMuted = CA.muted(device.id) ?? false
        }
    }

    // MARK: Device selection

    func selectOutput(_ device: AudioDevice) {
        guard live else { return }
        _ = CA.setDefaultOutput(device.id)
        refreshDevices()
    }

    /// Picking an input is a choice the headset-microphone blocker must respect: it is
    /// remembered, and a contradiction is reported instead of being undone in silence.
    func selectInput(_ device: AudioDevice) {
        guard live else { return }
        store.global.explicitInputUID = device.uid
        _ = CA.setDefaultInput(device.id)
        refreshDevices()
    }

    /// "Let the blocker act": the explicit choice is dropped, the blocker moves the input
    /// off the headset microphone again.
    func restoreBlocker() {
        store.global.explicitInputUID = nil
        micConflict = false
    }

    // MARK: Keyboard keys

    /// Switched by the user: the macOS permission is asked for now, never at launch.
    func toggleKeyboard(_ on: Bool) {
        guard live else { return }
        guard on else { store.global.keyboardControlForDisplays = false; return }
        if !KeyboardVolumeController.accessibilityTrusted(prompt: true) {
            keyboardDenied = true
            return
        }
        keyboardDenied = false
        store.global.keyboardControlForDisplays = true
    }

    func updateKeyboard() {
        guard live else { return }
        let want = store.global.keyboardControlForDisplays && route == .ddc
        keyboard.update(enabled: want)
        if want && !keyboard.isOn {
            if keyboard.start() { keyboardActive = true } else { keyboardDenied = true; keyboardActive = false }
        } else if !want && keyboard.isOn {
            keyboard.stop()
            keyboardActive = false
        } else {
            keyboardActive = want && keyboard.isOn
        }
    }

    func applyMediaKey(_ action: MediaKeyAction) {
        switch action {
        case .step(let delta):
            if let v = panelVolume { setPanelVolume(min(1, max(0, v + Double(delta) / Double(max(1, ddcMaximum))))) }
            panelOpened()
        case .toggleMute: toggleMute()
        }
    }

    // MARK: The system Sound button

    func openSoundSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!)
    }

    func openControlCenterSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension")!)
    }

    func dismissAppleSoundHint() {
        store.global.appleSoundHintShown = true
    }

    // MARK: Bar icon

    /// The icons, from muted (or silent) to full volume, like the system Sound icon.
    static let barSymbols = ["speaker.slash.fill", "speaker.wave.1.fill",
                             "speaker.wave.2.fill", "speaker.wave.3.fill"]

    /// The menu bar icon follows the volume and the mute.
    var barSymbol: String {
        let v = panelVolume ?? 0
        if panelMuted || panelVolume == nil || v < 0.005 { return AppModel.barSymbols[0] }
        if v < 0.33 { return AppModel.barSymbols[1] }
        if v < 0.66 { return AppModel.barSymbols[2] }
        return AppModel.barSymbols[3]
    }

    // MARK: Display ↔ audio device matching

    struct DisplayProbe {
        var reply: DDC.Reply?
        var mute: DDC.Reply?
        var controller: RealDDCVolume?
    }

    private func cachedDisplayReply(_ uid: String) -> DisplayProbe? { displayCache[uid] }

    private func cacheDisplayReply(_ uid: String, _ probe: DisplayProbe) { displayCache[uid] = probe }

    /// A display output and the screen behind it usually carry the same name (the monitor's
    /// product name); some Macs report it slightly differently, so a containment match is
    /// tried too, and a single screen is accepted as the obvious match.
    static func matchDisplay(audioName: String, displays: [DDCDisplay]) -> DDCDisplay? {
        let a = normalizeName(audioName)
        guard !a.isEmpty else { return nil }
        if let exact = displays.first(where: { normalizeName($0.name) == a }) { return exact }
        if let contains = displays.first(where: {
            let n = normalizeName($0.name); return !n.isEmpty && (a.contains(n) || n.contains(a))
        }) { return contains }
        if displays.count == 1 { return displays[0] }
        return nil
    }

    static func normalizeName(_ s: String) -> String {
        String(s.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }
}
