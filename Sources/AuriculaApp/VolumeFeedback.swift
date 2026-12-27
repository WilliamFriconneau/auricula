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

    /// Watches scroll events over the app's own menu bar item. macOS may hand them to the app or
    /// keep them elsewhere (the menu bar is drawn by another process), so both routes are watched.
    /// Neither needs a permission for the wheel.
    func watchIconScroll() {
        NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            let onItem = MainActor.assumeIsolated { self?.scrolled(event) ?? false }
            return onItem ? nil : event
        }
        NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated { _ = self?.scrolled(event) }
        }
    }

    /// Changes the volume if the pointer is on the menu bar item. True when it was.
    private func scrolled(_ event: NSEvent) -> Bool {
        let pointer = NSEvent.mouseLocation
        // One point of slack: at the very top of the screen the pointer sits on the frame's edge.
        let onItem = NSApp.windows.contains {
            $0.className.contains("NSStatusBarWindow") && $0.frame.insetBy(dx: 0, dy: -1).contains(pointer)
        }
        guard onItem else { return false }
        scrollVolume(ScrollVolumePolicy.delta(deltaY: Double(event.scrollingDeltaY),
                                              precise: event.hasPreciseScrollingDeltas,
                                              inverted: event.isDirectionInvertedFromDevice,
                                              momentum: !event.momentumPhase.isEmpty))
        return true
    }

    func scrollVolume(_ delta: Double) {
        guard store.global.scrollOnIcon, delta != 0, let volume = panelVolume else { return }
        // Like the volume keys, turning the sound up ends the mute.
        let unmutes = delta > 0 && panelMuted
        if unmutes { setPanelMuted(false) }
        let next = min(1, max(0, volume + delta))
        if next != volume { setPanelVolume(next) }
        showVolumeHUD()
        if next != volume { playVolumeFeedback() }
    }
}
