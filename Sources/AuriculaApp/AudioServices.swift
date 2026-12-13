// SPDX-License-Identifier: GPL-3.0-or-later
import CoreAudio
import Foundation
import AuriculaCore

/// Keeps the default input off Bluetooth headset microphones (avoids the switch to the
/// HFP/SCO call codec). Known limit: an app that opens the headset microphone directly,
/// instead of following the system default, still triggers the call codec.
@MainActor
final class MicGuard {
    private var listeners: [CA.Listener] = []
    var settings: () -> SettingsStore = { SettingsStore() }
    var onAction: ((String) -> Void)?

    func start() {
        guard listeners.isEmpty else { return }
        let handler: () -> Void = { [weak self] in self?.evaluate() }
        listeners = [
            CA.Listener(CA.system, CA.address(kAudioHardwarePropertyDefaultInputDevice), handler),
            CA.Listener(CA.system, CA.address(kAudioHardwarePropertyDevices), handler),
        ].compactMap { $0 }
        evaluate()
    }

    func stop() { listeners.removeAll() }

    func evaluate() {
        let devices = CA.devices()
        let inputs = devices.filter(\.hasInput)
        guard let currentID = CA.defaultDevice(input: true),
              let current = inputs.first(where: { $0.id == currentID }) else { return }
        guard let target = MicPolicy.replacement(current: current.inputInfo, inputs: inputs.map(\.inputInfo),
                                                 settings: settings()) else { return }
        if CA.setDefaultInput(target.id) == noErr {
            onAction?(Loc.t("Input moved from %@ to %@.", current.name, target.name))
        } else {
            onAction?(Loc.t("Could not change the input device."))
        }
        // macOS can re-select the headset right after a connection: check again shortly.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self, CA.defaultDevice(input: true) == current.id else { return }
            if CA.setDefaultInput(target.id) == noErr { self.onAction?(Loc.t("Input moved again to %@.", target.name)) }
        }
    }
}

enum LimiterMode: Equatable {
    case off
    case signalLimiter
    case volumeCap
    case failed(UserMessage)

    var label: String {
        switch self {
        case .off: return Loc.t("Limiter off")
        case .signalLimiter: return Loc.t("Signal limiter active")
        case .volumeCap: return Loc.t("Volume cap active")
        case .failed(let why): return Loc.t("Signal limiter unavailable (%@). Volume cap active.", Loc.t(why))
        }
    }
}

/// Chooses between the real signal limiter (process tap, macOS 14.2+) and the volume-cap
/// fallback, and keeps the limiter ceiling in step with the device volume.
@MainActor
final class LimiterController {
    private(set) var mode: LimiterMode = .off
    private var tap: AnyObject?
    private var timer: Timer?
    private var volumeListeners: [CA.Listener] = []
    private var device: AudioDevice?
    private var settings = AudioSettings()
    private var silentTicks = 0
    var onChange: ((LimiterMode, Double?) -> Void)?

    static var signalLimiterAvailable: Bool {
        if #available(macOS 14.2, *) { return true }
        return false
    }

    func update(device: AudioDevice?, settings: AudioSettings) {
        let deviceChanged = device?.uid != self.device?.uid
        self.device = device
        self.settings = settings
        guard let device, device.hasOutput, settings.limiterEnabled else { stopAll(); report(); return }
        // Only act on headphones and earbuds, not on built-in speakers or HDMI/Display.
        guard OutputDevicePolicy.shouldAct(name: device.name, transport: OutputTransport(rawValue: device.transport)) else {
            stopAll(); report(); return
        }

        let wantSignal = !settings.useVolumeCap && LimiterController.signalLimiterAvailable
        if wantSignal {
            stopVolumeCap()
            if #available(macOS 14.2, *) {
                let t = (tap as? TapLimiter) ?? TapLimiter()
                tap = t
                if deviceChanged || !t.isRunning || t.outputUID != device.uid {
                    do { try t.start(outputUID: device.uid); mode = .signalLimiter; silentTicks = 0 } catch {
                        t.stop(); mode = .failed((error as? UserFacingError)?.message ?? UserMessage("%@", Loc.describe(error)))
                        startVolumeCap(device)
                    }
                }
            }
        } else {
            stopTap()
            startVolumeCap(device)
        }
        startTimer()
        tick()
    }

    private func startVolumeCap(_ device: AudioDevice) {
        if case .failed = mode {} else { mode = .volumeCap }
        if volumeListeners.isEmpty {
            let h: () -> Void = { [weak self] in self?.enforceCap() }
            volumeListeners = ([kAudioObjectPropertyElementMain, 1, 2] as [AudioObjectPropertyElement]).compactMap {
                CA.Listener(device.id, CA.address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, $0), h)
            }
        }
        enforceCap()
    }

    private func enforceCap() {
        guard let device, settings.limiterEnabled, mode != .signalLimiter, let vol = CA.volumeDB(device.id) else { return }
        let cap = LevelMath.volumeCapDB(targetDB: settings.targetDB, calibratedMaxDB: settings.calibratedMaxDB)
        if vol > cap + 0.5 { CA.setVolumeScalar(device.id, CA.scalar(forVolumeDB: cap, device: device.id)) }
    }

    private func startTimer() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard let device else { report(); return }
        let volumeDB = CA.volumeDB(device.id) ?? 0
        var level: Double?
        if #available(macOS 14.2, *), let t = tap as? TapLimiter, t.isRunning {
            t.shared.ceilingDBFS = Float(LevelMath.limiterCeilingDBFS(targetDB: settings.targetDB,
                                                                      calibratedMaxDB: settings.calibratedMaxDB,
                                                                      volumeDB: volumeDB))
            let peak = Double(t.shared.outputPeak)
            level = peak > 0 ? LevelMath.estimatedSPL(calibratedMaxDB: settings.calibratedMaxDB, volumeDB: volumeDB,
                                                      signalDBFS: LevelMath.db(fromLinear: peak)) : nil
            // Safety: if other apps play but the tap only delivers digital silence, the capture
            // permission was probably refused. Fall back so the user is not left muted.
            if otherProcessIsPlaying() && t.shared.inputPeak == 0 { silentTicks += 1 } else { silentTicks = 0 }
            if silentTicks >= 16 {
                t.stop()
                mode = .failed("no sound received; is system audio recording allowed?")
                startVolumeCap(device)
            }
        } else if settings.limiterEnabled || mode == .off {
            // No signal metering without the tap: show the full-scale estimate at this volume.
            level = LevelMath.estimatedSPL(calibratedMaxDB: settings.calibratedMaxDB, volumeDB: volumeDB, signalDBFS: 0)
        }
        onChange?(mode, level)
    }

    private func report() { onChange?(mode, nil) }

    private func stopTap() {
        if #available(macOS 14.2, *) { (tap as? TapLimiter)?.stop() }
    }

    private func stopVolumeCap() { volumeListeners.removeAll() }

    func stopAll() {
        stopTap()
        stopVolumeCap()
        timer?.invalidate()
        timer = nil
        mode = .off
    }
}
