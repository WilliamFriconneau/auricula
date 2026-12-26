// SPDX-License-Identifier: GPL-3.0-or-later
import Combine
import CoreAudio
import Foundation
import Sparkle
import AuriculaCore

/// Sparkle updates. Absent (no menu, no network) until Info.plist has `SUFeedURL` and `SUPublicEDKey`.
@MainActor
final class Updater: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = Updater()

    private var controller: SPUStandardUpdaterController?
    private var gate = UpdateInstallGate()
    private var install: (() -> Void)?
    private var timer: Timer?

    var isAvailable: Bool { controller != nil }

    var checksAutomatically: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set {
            objectWillChange.send()
            controller?.updater.automaticallyChecksForUpdates = newValue
        }
    }

    func start() {
        let info = Bundle.main.infoDictionary
        guard controller == nil,
              UpdateConfiguration.isUsable(feedURL: info?["SUFeedURL"] as? String,
                                           publicKey: info?["SUPublicEDKey"] as? String) else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self,
                                                  userDriverDelegate: nil)
    }

    func checkNow() { controller?.checkForUpdates(nil) }

    nonisolated func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                             immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        MainActor.assumeIsolated { waitForQuiet(then: immediateInstallHandler) }
        return true
    }

    private func waitForQuiet(then handler: @escaping () -> Void) {
        install = handler
        gate = UpdateInstallGate()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tryInstall() }
        }
    }

    private func tryInstall() {
        guard gate.mayInstall(soundPlaying: audioActivity(input: false), microphoneInUse: audioActivity(input: true),
                              now: Date()) else { return }
        timer?.invalidate()
        timer = nil
        install?()
    }
}

/// Whether another app plays (or records) right now; `nil` when macOS does not answer.
private func audioActivity(input: Bool) -> Bool? {
    if #available(macOS 14.2, *) {
        // Per process, so that our own limiter does not count.
        let processes = CA.array(CA.system, CA.address(kAudioHardwarePropertyProcessObjectList))
        guard !processes.isEmpty else { return nil }
        let selector = input ? kAudioProcessPropertyIsRunningInput : kAudioProcessPropertyIsRunningOutput
        let me = getpid()
        return processes.contains { object in
            (CA.get(object, CA.address(kAudioProcessPropertyPID), pid_t(0)) ?? 0) != me
                && (CA.get(object, CA.address(selector), UInt32(0)) ?? 0) != 0
        }
    }
    let selector = input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
    guard let device = CA.get(CA.system, CA.address(selector), AudioObjectID(0)) else { return nil }
    // No microphone at all: nothing can be recording.
    if device == kAudioObjectUnknown { return false }
    return CA.get(device, CA.address(kAudioDevicePropertyDeviceIsRunningSomewhere), UInt32(0)).map { $0 != 0 }
}
