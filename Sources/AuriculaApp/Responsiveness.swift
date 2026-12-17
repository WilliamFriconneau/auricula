// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import AuriculaCore

enum AppControl {
    /// Quits at once. If the normal termination does not finish (a stuck app), the process
    /// still ends: the menu's Quit must always work.
    @MainActor static func quit() {
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 1.5) { exit(0) }
        NSApplication.shared.terminate(nil)
    }
}

/// Pings the main thread once a second from a background queue. If it stops answering for
/// `HangDetector.limit` seconds the app ends itself rather than staying frozen with the menu dead.
final class MainThreadWatchdog: @unchecked Sendable {
    static let shared = MainThreadWatchdog()
    private let queue = DispatchQueue(label: "auricula.watchdog", qos: .utility)
    private var detector = HangDetector(now: ProcessInfo.processInfo.systemUptime)
    private var timer: DispatchSourceTimer?

    func start() {
        queue.async { [self] in
            guard timer == nil else { return }
            detector.pong(at: ProcessInfo.processInfo.systemUptime)
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now() + 1, repeating: 1)
            t.setEventHandler { [self] in
                let now = ProcessInfo.processInfo.systemUptime
                if detector.isHung(at: now) {
                    NSLog("Auricula: the main thread stopped answering; quitting")
                    exit(70)
                }
                DispatchQueue.main.async { [self] in
                    let at = ProcessInfo.processInfo.systemUptime
                    queue.async { detector.pong(at: at) }
                }
            }
            t.resume()
            timer = t
        }
    }
}
