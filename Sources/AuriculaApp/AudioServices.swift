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
    /// The user's explicit input choice contradicts the blocker: the app says it, and moves nothing.
    var onConflict: (() -> Void)?
    var onConflictClear: (() -> Void)?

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
        switch MicPolicy.decide(current: current.inputInfo, inputs: inputs.map(\.inputInfo),
                                settings: settings()) {
        case .conflict:
            onConflict?()
        case .leave:
            onConflictClear?()
        case .move(let target):
            onConflictClear?()
            if CA.setDefaultInput(target.id) == noErr {
                onAction?(Loc.t("Input moved from %@ to %@.", current.name, target.name))
            } else {
                onAction?(Loc.t("Could not change the input device."))
            }
            // macOS can re-select the headset right after a connection: check again shortly.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self else { return }
                let now = CA.devices().filter(\.hasInput)
                let id = CA.defaultDevice(input: true)
                guard let target = MicPolicy.moveAgain(from: current.id,
                                                       current: now.first { $0.id == id }?.inputInfo,
                                                       inputs: now.map(\.inputInfo),
                                                       settings: self.settings()) else { return }
                if CA.setDefaultInput(target.id) == noErr { self.onAction?(Loc.t("Input moved again to %@.", target.name)) }
            }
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
    private var ceilingListeners: [CA.Listener] = []
    private var capDeviceID: AudioObjectID?
    private let capEngine = VolumeCapEngine()
    private let readQueue = DispatchQueue(label: "auricula.limiter.read", qos: .utility)
    private var device: AudioDevice?
    private var plan: LimiterPlan?
    private var silentTicks = 0
    var onChange: ((LimiterMode) -> Void)?

    static var signalLimiterAvailable: Bool {
        if #available(macOS 14.2, *) { return true }
        return false
    }

    /// `plan` is nil unless the output is a headphone chosen by the user with its limiter on.
    func update(device: AudioDevice?, plan: LimiterPlan?) {
        let deviceChanged = device?.uid != self.device?.uid
        self.device = device
        self.plan = plan
        guard let device, device.hasOutput, let plan else { stopAll(); report(); return }
        let settings = plan

        let wantSignal = !settings.useVolumeCap && LimiterController.signalLimiterAvailable
        if wantSignal {
            stopVolumeCap()
            if #available(macOS 14.2, *) {
                let t = (tap as? TapLimiter) ?? TapLimiter()
                tap = t
                // The volume is not read yet: assume it is at its maximum, so nothing is
                // louder than the limit before the first measurement (start, output change).
                if deviceChanged || !t.isRunning || t.outputUID != device.uid {
                    t.shared.ceilingDBFS = LimiterController.ceilingDBFS(for: settings, volumeDB: nil)
                }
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
        watchCeiling(device)
        startTimer()
        tick()
    }

    /// Ceiling for a device volume; nil (unknown) counts as full volume.
    nonisolated static func ceilingDBFS(for plan: LimiterPlan, volumeDB: Double?) -> Float {
        Float(LevelMath.limiterCeilingDBFS(targetDB: plan.targetDB, calibratedMaxDB: plan.calibratedMaxDB,
                                           volumeDB: volumeDB ?? 0))
    }

    /// Reads the volume and sets the tap ceiling. Only ever runs on `readQueue`, so an older
    /// reading cannot overwrite a newer one.
    private func ceilingRefresh(_ id: AudioObjectID) -> (() -> Void)? {
        guard #available(macOS 14.2, *), let t = tap as? TapLimiter, let plan else { return nil }
        let shared = t.shared
        return { shared.ceilingDBFS = LimiterController.ceilingDBFS(for: plan, volumeDB: CA.volumeDB(id)) }
    }

    /// The ceiling follows the volume at once, not only at the next timer tick.
    private func watchCeiling(_ device: AudioDevice) {
        ceilingListeners.removeAll()
        guard case .signalLimiter = mode, let refresh = ceilingRefresh(device.id) else { return }
        ceilingListeners = ([kAudioObjectPropertyElementMain, 1, 2] as [AudioObjectPropertyElement]).compactMap {
            CA.Listener(device.id, CA.address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, $0),
                        queue: readQueue, refresh)
        }
    }

    private func startVolumeCap(_ device: AudioDevice) {
        if case .failed = mode {} else { mode = .volumeCap }
        guard let plan else { return }
        let id = device.id
        let cap = LevelMath.volumeCapDB(targetDB: plan.targetDB, calibratedMaxDB: plan.calibratedMaxDB)
        capEngine.configure(.init(
            read: { CA.volumeScalar(id) },
            capScalar: { CA.scalar(forVolumeDB: cap, device: id) },
            write: { CA.setVolumeScalar(id, $0) }))
        if capDeviceID != id || volumeListeners.isEmpty {
            capDeviceID = id
            let engine = capEngine
            let h: () -> Void = { engine.evaluate() }
            volumeListeners = ([kAudioObjectPropertyElementMain, 1, 2] as [AudioObjectPropertyElement]).compactMap {
                CA.Listener(id, CA.address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeOutput, $0),
                            queue: engine.queue, h)
            }
        }
    }

    private func startTimer() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        capEngine.onPause = { [weak self] in
            DispatchQueue.main.async { self?.capPaused() }
        }
    }

    /// The volume is read on a background queue; the main thread only updates the display.
    private func tick() {
        guard let device, plan != nil else { report(); return }
        let refresh = ceilingRefresh(device.id)
        // No notification may come if the volume was raised again before we looked.
        let engine = capEngine
        engine.queue.async { engine.evaluate() }
        readQueue.async { [weak self] in
            refresh?()
            DispatchQueue.main.async { self?.finishTick(device: device) }
        }
    }

    private func finishTick(device current: AudioDevice) {
        guard let device, device.id == current.id, plan != nil else { return }
        if #available(macOS 14.2, *), let t = tap as? TapLimiter, t.isRunning {
            // Safety: if other apps play but the tap only delivers digital silence, the capture
            // permission was probably refused. Fall back so the user is not left muted.
            if otherProcessIsPlaying() && t.shared.inputPeak == 0 { silentTicks += 1 } else { silentTicks = 0 }
            if silentTicks >= 16 {
                t.stop()
                mode = .failed("no sound received; is system audio recording allowed?")
                startVolumeCap(device)
            }
        }
        onChange?(mode)
    }

    /// The safety net paused the cap: the device kept changing its own volume.
    private func capPaused() {
        NSLog("Auricula: volume cap paused for a few seconds (the output keeps changing its own volume)")
    }

    private func report() { onChange?(mode) }

    private func stopTap() {
        if #available(macOS 14.2, *) { (tap as? TapLimiter)?.stop() }
    }

    private func stopVolumeCap() {
        volumeListeners.removeAll()
        capDeviceID = nil
        capEngine.configure(nil)
    }

    func stopAll() {
        stopTap()
        stopVolumeCap()
        ceilingListeners.removeAll()
        timer?.invalidate()
        timer = nil
        mode = .off
    }
}
