// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import AuriculaCore

/// Says why Auricula did not start again after repeated freezes.
@MainActor public func showHangStoppedMessage() { HangHandler.showStoppedMessage() }

enum AppControl {
    /// Quits at once. If the normal termination does not finish (a stuck app), the process
    /// still ends: the menu's Quit must always work.
    @MainActor static func quit() {
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 1.5) { exit(0) }
        NSApplication.shared.terminate(nil)
    }
}

/// Pings the main thread once a second from a background queue. If it stops answering for
/// `HangDetector.limit` seconds the app notes where it was stuck, then starts again (at most
/// `HangRecovery.maxRestarts` times in ten minutes) rather than staying frozen with the menu dead.
/// It does not see a menu that stops responding while the main thread still answers.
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
                    NSLog("Auricula: the main thread stopped answering")
                    HangHandler.recover()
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

/// Runs on the watchdog queue while the main thread is stuck: nothing here may wait for it.
enum HangHandler {
    /// Argument of the instance that only says why Auricula stopped.
    static let stoppedArgument = "--hang-stopped"

    private static var folder: URL {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/Auricula", isDirectory: true)
    }

    static func recover() -> Never {
        let history = folder.appendingPathComponent("restarts.json")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let previous = (try? Data(contentsOf: history))
            .flatMap { try? JSONDecoder().decode([Date].self, from: $0) } ?? []
        var decision = HangRecovery.decide(previous: previous, now: Date())
        // Without a saved history there is no limit on restarts: do not restart.
        if (try? JSONEncoder().encode(decision.history).write(to: history, options: .atomic)) == nil {
            decision.restart = false
        }
        note("main thread silent; " + (decision.restart ? "restarting" : "stopping") + "\n" + trace())
        relaunch(arguments: decision.restart ? Array(CommandLine.arguments.dropFirst()) : [stoppedArgument])
        exit(70)
    }

    private static func note(_ text: String) {
        let url = folder.appendingPathComponent("watchdog.log")
        var log = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        log += ISO8601DateFormatter().string(from: Date()) + " " + text + "\n"
        try? String(log.suffix(100_000)).write(to: url, atomically: true, encoding: .utf8)
    }

    /// Written in the log file, not shown in the app.
    private static let noTrace = "(no trace)"

    private static func trace() -> String {
        let report = folder.appendingPathComponent("sample.tmp")
        defer { try? FileManager.default.removeItem(at: report) }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/sample")
        task.arguments = [String(getpid()), "1", "-file", report.path]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        let done = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in done.signal() }
        guard (try? task.run()) != nil else { return noTrace }
        if done.wait(timeout: .now() + 15) == .timedOut { task.terminate(); return noTrace }
        let text = (try? String(contentsOf: report, encoding: .utf8)) ?? ""
        return HangRecovery.mainThreadTrace(sampleReport: text)
    }

    /// A helper waits for this process to end, then opens the same app again.
    private static func relaunch(arguments: [String]) {
        guard Bundle.main.bundlePath.hasSuffix(".app") else { return }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; shift; "
                          + "app=\"$1\"; shift; exec /usr/bin/open -n \"$app\" --args \"$@\"",
                          "sh", String(getpid()), Bundle.main.bundlePath] + arguments
        try? task.run()
    }

    @MainActor static func showStoppedMessage() {
        let alert = NSAlert()
        alert.messageText = Loc.t("Auricula stopped")
        alert.informativeText = Loc.t("Auricula has frozen several times in ten minutes, so it was not started again. Open it again from Applications.")
        NSApplication.shared.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
