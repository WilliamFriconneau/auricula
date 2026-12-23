// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Foundation
import AuriculaCore

/// The system volume sound, for the changes Auricula makes itself (macOS plays its own for the
/// keys it handles).
struct VolumeFeedback {
    static let sound = "/System/Library/LoginPlugins/BezelServices.loginPlugin/Contents/Resources/volume.aiff"

    /// Read again at every change, so switching the option takes effect at once.
    var optionOn: () -> Bool = {
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        let value = CFPreferencesCopyAppValue(VolumeFeedbackPolicy.preferenceKey as CFString, kCFPreferencesAnyApplication)
        return (value as? NSNumber)?.boolValue ?? false
    }

    /// Played by a separate process, so the signal limiter lowers it like any other sound
    /// (its tap leaves out Auricula's own audio).
    var play: () -> Void = {
        let player = Process()
        player.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
        player.arguments = [VolumeFeedback.sound]
        do { try player.run() } catch { NSLog("Auricula: volume sound not played (\(error.localizedDescription))") }
    }

    /// Changes closer together than this make one sound, after the last one; it also leaves
    /// the volume cap the time to lower the volume first.
    var delay: TimeInterval = 0.15
}

extension AppModel {

    func playVolumeFeedback(shift: Bool = false) {
        pendingFeedback?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.panelVolume != nil, !self.panelMuted,
                  VolumeFeedbackPolicy.plays(optionOn: self.feedback.optionOn(), shift: shift) else { return }
            self.feedback.play()
        }
        pendingFeedback = work
        DispatchQueue.main.asyncAfter(deadline: .now() + feedback.delay, execute: work)
    }

    // MARK: Scrolling over the menu bar icon

    /// Watches scroll events over the app's own menu bar item: no permission needed.
    func watchIconScroll() {
        NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, let window = event.window, window.className.contains("NSStatusBarWindow")
            else { return event }
            let delta = ScrollVolumePolicy.delta(deltaY: Double(event.scrollingDeltaY),
                                                 precise: event.hasPreciseScrollingDeltas,
                                                 inverted: event.isDirectionInvertedFromDevice,
                                                 momentum: !event.momentumPhase.isEmpty)
            MainActor.assumeIsolated { self.scrollVolume(delta) }
            return nil
        }
    }

    func scrollVolume(_ delta: Double) {
        guard store.global.scrollOnIcon, delta != 0, let volume = panelVolume else { return }
        // Like the volume keys, turning the sound up ends the mute.
        let unmutes = delta > 0 && panelMuted
        if unmutes { setPanelMuted(false) }
        let next = min(1, max(0, volume + delta))
        guard next != volume else { return }
        setPanelVolume(next)
        playVolumeFeedback()
    }
}
