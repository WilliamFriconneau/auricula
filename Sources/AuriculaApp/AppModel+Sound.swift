// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import CoreAudio
import Foundation
import AuriculaCore

// The sound-panel side of the model: how the volume of the active output is read and set,
// how a display picks its control route (DDC/CI or nothing), how the inputs are chosen, and the keyboard keys. AppModel.swift holds the
// published state; this file holds the behaviour.
extension AppModel {

    // MARK: Routes

    var isDisplayOutput: Bool { output.map { OutputTransport(rawValue: $0.transport) == .display } ?? false }

    /// True when the active output's volume is the system one (not a screen).
    var usesSystemVolume: Bool { !isDisplayOutput }

    /// Re-reads what the panel shows for the active output. Cheap for a normal output; a
    /// display is probed in the background, because a DDC/CI exchange takes a few hundred
    /// milliseconds and must never touch the main thread.
    func refreshVolumeState() {
        guard live else { return }
        bindVolumeListeners()
        guard let device = output else {
            useSystemVolume(nil); return
        }
        if isDisplayOutput {
            resolveDisplayRoute(for: device)
        } else {
            useSystemVolume(device)
        }
    }

    /// The output is not a screen: the panel follows the system volume and the volume keys
    /// go back to macOS.
    func useSystemVolume(_ device: AudioDevice?) {
        route = .coreAudio
        volumeNote = nil
        if let device, live {
            panelVolume = CA.volumeScalar(device.id).map { Double($0) }
            panelMuted = CA.muted(device.id) ?? false
        } else if device == nil {
            panelVolume = nil
        }
        updateKeyboard()
    }

    /// Looks for the screen behind a display output and asks it for its volume, then picks
    /// the route (see DisplayVolumePolicy). A screen already asked is not asked again for
    /// 20 seconds; any screen change empties that cache.
    func resolveDisplayRoute(for device: AudioDevice) {
        let uid = device.uid
        if let cached = displayCache[uid], Date().timeIntervalSince(cached.date) < 20 {
            finishDisplayRoute(device: device, probe: cached)
            return
        }
        // Until the screen answers, nothing from the previous output can be moved.
        route = .notAdjustable
        panelVolume = nil
        panelMuted = false
        volumeNote = Loc.t("Asking the screen…")
        ddcWorkQueue.async { [weak self] in
            let displays = DisplayRegistry.onlineDisplays()
            var probe = DisplayProbe()
            if let i = DisplayMatcher.index(audioUID: uid, edidUUIDs: displays.map(\.edidUUID)) {
                let controller = RealDDCVolume(display: displays[i])
                probe.reply = controller.readVolume()
                if case .value? = probe.reply {
                    probe.controller = controller
                    probe.mute = controller.readMute()
                }
            }
            DispatchQueue.main.async {
                guard let self, self.output?.uid == uid else { return }
                self.displayCache[uid] = probe
                self.finishDisplayRoute(device: device, probe: probe)
            }
        }
    }

    private func finishDisplayRoute(device: AudioDevice, probe: DisplayProbe) {
        if case .value(let current, let max)? = probe.reply, max > 0, let controller = probe.controller {
            ddcByOutput[device.uid] = controller
            ddcMaximum = max
            route = DisplayVolumePolicy.route(ddcResponds: true)
            volumeNote = nil
            panelVolume = DDC.normalizedVolume(current: current, maximum: max)
            if case .value(let m, _)? = probe.mute {
                ddcMuteSupported = true
                panelMuted = m == DDC.Mute.on
            } else {
                ddcMuteSupported = false
                panelMuted = false
            }
        } else {
            ddcByOutput[device.uid] = nil
            route = DisplayVolumePolicy.route(ddcResponds: false)
            panelVolume = nil
            panelMuted = false
            volumeNote = Loc.t("This screen does not accept volume control. Use the screen’s buttons.")
        }
        updateKeyboard()
    }

    /// A screen was plugged, unplugged or reconfigured: forget what was learnt.
    func screensChanged() {
        displayCache.removeAll()
        ddcByOutput.removeAll()
        pendingDDCWrites.removeAll()
        keyStepsWaiting = nil
        refreshVolumeState()
    }

    // MARK: Volume

    /// The panel slider moved: apply at once (the write itself is coalesced for DDC screens).
    func setPanelVolume(_ v: Double) {
        panelVolume = v
        guard let device = output else { return }
        if isDisplayOutput {
            switch route {
            case .ddc:
                let raw = DDC.rawVolume(v, maximum: ddcMaximum)
                displayCache[device.uid]?.noteVolume(raw)
                scheduleDDCWrite(raw, uid: device.uid)
            case .coreAudio, .notAdjustable: break
            }
        } else if live {
            CA.setVolumeScalar(device.id, Float32(v))
        } else if let ddc = ddcByOutput[device.uid] {
            _ = ddc.writeVolume(DDC.rawVolume(v, maximum: ddcMaximum))
        }
    }

    func setPanelMuted(_ on: Bool) {
        // Showing "muted" while the screen keeps playing would be a lie.
        if isDisplayOutput && !ddcMuteSupported { return }
        panelMuted = on
        guard let device = output else { return }
        if isDisplayOutput {
            switch route {
            case .ddc:
                displayCache[device.uid]?.noteMute(on)
                if let ddc = ddcByOutput[device.uid] {
                    writeToScreen(ddc, uid: device.uid) { ddc.writeMute(on) }
                }
            case .coreAudio, .notAdjustable: break
            }
        } else if live {
            _ = CA.setMuted(device.id, on)
        } else if let ddc = ddcByOutput[device.uid] {
            _ = ddc.writeMute(on)
        }
    }

    func toggleMute() { setPanelMuted(!panelMuted) }

    /// Draws the HUD for a change made outside the panel: the keys taken from macOS and scrolling
    /// over the menu bar icon. A panel slider is already on screen; it shows its own value.
    func showVolumeHUD() {
        guard let volume = panelVolume else { return }
        let content = VolumeHUDContent(symbol: barSymbol,
                                       fraction: VolumeHUDPolicy.fraction(volume: volume, muted: panelMuted),
                                       muted: panelMuted,
                                       speech: Loc.t(barSpeech))
        volumeHUD = content
        volumeHUDController?.show(content)
        volumeHUDObserver?(content)
    }

    /// DDC writes go through a monitor's slow bus: at most one write per 120 ms and a single
    /// trailing write. A value waiting to be sent stays bound to the screen it was meant for.
    private func scheduleDDCWrite(_ raw: UInt16, uid: String) {
        guard let ddc = ddcByOutput[uid] else { return }
        let since = Date().timeIntervalSince(lastDDCWriteAt)
        if since >= 0.12, pendingDDCWrites[uid] == nil {
            lastDDCWriteAt = Date()
            writeToScreen(ddc, uid: uid) { ddc.writeVolume(raw) }
            return
        }
        let alreadyWaiting = pendingDDCWrites[uid] != nil
        pendingDDCWrites[uid] = raw
        guard !alreadyWaiting else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, 0.12 - since)) { [weak self] in
            guard let self, let raw = self.pendingDDCWrites.removeValue(forKey: uid) else { return }
            self.scheduleDDCWrite(raw, uid: uid)
        }
    }

    /// A failed write is confirmed by a read before the screen is given up.
    private func writeToScreen(_ ddc: DDCVolumeControlling, uid: String, _ write: @escaping () -> Bool) {
        ddcWorkQueue.async { [weak self] in
            if write() { return }
            if case .value? = ddc.readVolume() { return }
            DispatchQueue.main.async { self?.screenStoppedAnswering(uid: uid) }
        }
    }

    /// No slider for a screen that no longer answers: it would move while nothing happens.
    private func screenStoppedAnswering(uid: String) {
        guard let device = output, device.uid == uid, route == .ddc else { return }
        displayCache[uid] = nil
        pendingDDCWrites[uid] = nil
        finishDisplayRoute(device: device, probe: DisplayProbe())
    }

    /// The panel just opened: read the screen's own volume again, the only moment the DDC bus
    /// is read outside a device change.
    func panelOpened() {
        syncKeyboardPermission()
        guard isDisplayOutput, let device = output else { return }
        // A screen given up earlier may answer again.
        if route == .notAdjustable { refreshVolumeState(); return }
        guard route == .ddc,
              let ddc = ddcByOutput[device.uid] else { return }
        ddcWorkQueue.async { [weak self] in
            let reply = ddc.readVolume()
            DispatchQueue.main.async {
                guard let self, self.output?.uid == device.uid else { return }
                guard case .value(let current, let max)? = reply, max > 0 else {
                    self.screenStoppedAnswering(uid: device.uid)
                    return
                }
                self.ddcMaximum = max
                self.displayCache[device.uid]?.noteVolume(current)
                self.panelVolume = DDC.normalizedVolume(current: current, maximum: max)
            }
        }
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
        if !isDisplayOutput {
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

    /// "Use another microphone": the explicit choice is dropped, the blocker moves the input
    /// off the headset microphone again.
    func restoreBlocker() {
        store.global.explicitInputUID = nil
        micConflict = false
    }

    // MARK: Keyboard keys

    /// Switched by the user: the macOS permission is asked for now, never at launch.
    func toggleKeyboard(_ on: Bool) {
        guard live else { return }
        guard on else {
            // Switched off by the user: a later permission must not switch it back on.
            publishKeyboardDenied(false)
            store.global.keyboardOptedOut = true
            store.global.keyboardControlForDisplays = false
            return
        }
        store.global.keyboardOptedOut = false
        if !KeyboardVolumeController.accessibilityTrusted(prompt: true) {
            publishKeyboardDenied(true)
            return
        }
        publishKeyboardDenied(false)
        store.global.keyboardControlForDisplays = true
    }

    /// The permission can be given or withdrawn in System Settings while the app runs. The pane
    /// reads it again every second, so only a real change goes out to the views.
    func syncKeyboardPermission() {
        guard live else { return }
        let trusted = KeyboardVolumeController.accessibilityTrusted(prompt: false)
        let next = KeyboardPermissionPolicy.resolve(trusted: trusted, refused: keyboardDenied,
                                                    optionOn: store.global.keyboardControlForDisplays,
                                                    optedOut: store.global.keyboardOptedOut)
        if !trusted {
            keyboard.stop()
            publishKeyboardActive(false)
        }
        publishKeyboardDenied(next.refused)
        if store.global.keyboardControlForDisplays != next.optionOn {
            store.global.keyboardControlForDisplays = next.optionOn
        }
        updateKeyboard()
    }

    /// Gives the volume keys back to macOS. The stored choice stays, so they come back at the
    /// next launch.
    func releaseKeys() {
        keyboard.stop()
        publishKeyboardActive(false)
    }

    func updateKeyboard() {
        let want = store.global.keyboardControlForDisplays && route == .ddc
        keyboard.update(enabled: want, mute: ddcMuteSupported)
        guard live else { return }
        if want && !keyboard.isOn {
            if keyboard.start() {
                publishKeyboardActive(true)
            } else {
                publishKeyboardDenied(true)
                publishKeyboardActive(false)
            }
        } else if !want && keyboard.isOn {
            keyboard.stop()
            publishKeyboardActive(false)
        } else {
            publishKeyboardActive(want && keyboard.isOn)
        }
    }

    /// Only a changed keyboard state is published: a once-a-second reading that gives the same
    /// answer must not redraw the window.
    private func publishKeyboardDenied(_ value: Bool) {
        if let changed = PermissionPublication.changed(from: keyboardDenied, to: value) {
            keyboardDenied = changed
        }
    }

    private func publishKeyboardActive(_ value: Bool) {
        if let changed = PermissionPublication.changed(from: keyboardActive, to: value) {
            keyboardActive = changed
        }
    }

    /// Only keys taken from macOS come here, so the volume sound is not played twice.
    func applyMediaKey(_ action: MediaKeyAction, shift: Bool = false) {
        switch action {
        case .step(let delta):
            // One sixteenth per press, like macOS.
            let step = (delta > 0 ? 1.0 : -1.0) / 16
            if isDisplayOutput, route == .ddc, let uid = output?.uid, let ddc = ddcByOutput[uid] {
                stepScreenVolume(step, shift: shift, ddc: ddc, uid: uid)
            } else {
                moveVolume(by: step, shift: shift)
            }
        case .toggleMute:
            let wasMuted = panelMuted
            toggleMute()
            if panelMuted != wasMuted { showVolumeHUD() }
        }
    }

    private func moveVolume(by step: Double, shift: Bool) {
        if let v = panelVolume {
            setPanelVolume(min(1, max(0, v + step)))
            showVolumeHUD()
        }
        playVolumeFeedback(shift: shift)
    }

    /// The screen's own buttons may have moved its volume since the last read, so the first key
    /// of a burst starts from what the screen says now. The next ones are not read back: it
    /// would make the slider bounce.
    private func stepScreenVolume(_ step: Double, shift: Bool, ddc: DDCVolumeControlling, uid: String) {
        if keyStepsWaiting?.uid == uid {
            keyStepsWaiting?.steps.append((step, shift))
            return
        }
        if Date().timeIntervalSince(lastKeyStepAt) < 1 {
            lastKeyStepAt = Date()
            moveVolume(by: step, shift: shift)
            return
        }
        keyStepsWaiting = (uid, [(step, shift)])
        ddcWorkQueue.async { [weak self] in
            let reply = ddc.readVolume()
            DispatchQueue.main.async {
                guard let self, let waiting = self.keyStepsWaiting, waiting.uid == uid else { return }
                self.keyStepsWaiting = nil
                guard self.output?.uid == uid, self.route == .ddc else { return }
                guard case .value(let current, let max)? = reply, max > 0 else {
                    self.screenStoppedAnswering(uid: uid)
                    return
                }
                self.ddcMaximum = max
                self.displayCache[uid]?.noteVolume(current)
                self.panelVolume = DDC.normalizedVolume(current: current, maximum: max)
                self.lastKeyStepAt = Date()
                for press in waiting.steps { self.moveVolume(by: press.step, shift: press.shift) }
            }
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

    /// What the menu bar icon follows: the active output, its kind and the volume.
    private var barIconInput: (name: String, transport: OutputTransport, isHeadphone: Bool) {
        guard let device = output else { return ("", .unknown, false) }
        return (device.name, OutputTransport(rawValue: device.transport),
                store.output(device.key)?.isHeadphone ?? false)
    }

    /// The menu bar icon follows the active output, the volume and the mute.
    var barSymbol: String {
        let input = barIconInput
        return BarIconPolicy.symbol(name: input.name, transport: input.transport,
                                    isHeadphone: input.isHeadphone, volume: panelVolume, muted: panelMuted)
    }

    /// What VoiceOver reads for the icon: the same state as its symbol, named.
    var barSpeech: UserMessage {
        let input = barIconInput
        return BarIconPolicy.speech(name: input.name, transport: input.transport,
                                    isHeadphone: input.isHeadphone, volume: panelVolume, muted: panelMuted)
    }

    // MARK: What a screen answered

    struct DisplayProbe {
        var reply: DDC.Reply?
        var mute: DDC.Reply?
        var controller: DDCVolumeControlling?
        var date = Date()

        /// What Auricula has written since the probe: a cached answer must not bring an old value back.
        mutating func noteVolume(_ raw: UInt16) {
            if case .value(_, let max)? = reply { reply = .value(current: raw, maximum: max) }
        }

        mutating func noteMute(_ on: Bool) {
            if case .value(_, let max)? = mute { mute = .value(current: on ? DDC.Mute.on : DDC.Mute.off, maximum: max) }
        }
    }
}
