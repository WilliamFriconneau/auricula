// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import AuriculaCore

/// Reads the Accessibility permission once a second while the app runs, and writes a line in
/// `~/Library/Logs/Auricula/permissions.log` every time it changes. Two reasons, both about a
/// single visit to the machine: a box ticked or unticked in System Settings is noticed without a
/// relaunch, and the visit leaves a dated trace that can be read afterwards instead of being
/// watched. macOS answers per program, so this trace cannot be produced by a separate tool.
@MainActor
final class PermissionWatch {
    private var timer: Timer?
    private var last: PermissionState?

    /// Where the trace goes, next to the watchdog's log.
    static var logURL: URL {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/Auricula/permissions.log", isDirectory: false)
    }

    /// Starts reading. `onChange` runs on a real change only, so the caller can act once.
    func start(onChange: @escaping @MainActor (PermissionState) -> Void) {
        guard timer == nil else { return }
        read(onChange)
        // Made here and added to the main run loop in the common mode: scheduled in the default
        // mode, the reading stops while a menu is open, which is exactly when someone is looking at
        // the window and the System Settings beside it.
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.read(onChange) }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func read(_ onChange: @MainActor (PermissionState) -> Void) {
        let state = Permissions.state(.accessibility)
        guard PermissionJournal.isChange(from: last, to: state) else { return }
        last = state
        append(PermissionJournal.line(kind: .accessibility, state: state, at: Date()))
        onChange(state)
    }

    private func append(_ line: String) {
        let url = Self.logURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (existing + line + "\n").write(to: url, atomically: true, encoding: .utf8)
    }
}
