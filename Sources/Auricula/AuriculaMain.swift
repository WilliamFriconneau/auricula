// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI
import AuriculaApp

private let arguments = CommandLine.arguments

private func argument(after flag: String) -> String? {
    guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
    return arguments[i + 1]
}

@main
struct AuriculaEntry {
    @MainActor
    static func main() {
        // Prints the interface language and one translated string, then exits (packaging check).
        if let key = argument(after: "--l10n-probe") {
            print("\(Loc.language)\t\(Loc.t(key))")
            exit(0)
        }
        if let i = arguments.firstIndex(of: "--render-tab") {
            _ = NSApplication.shared
            guard i + 2 < arguments.count, let tab = SettingsTab(rawValue: arguments[i + 1]) else {
                let names = SettingsTab.allCases.map(\.rawValue).joined(separator: "|")
                FileHandle.standardError.write(Data("usage: --render-tab \(names) <png> --scenario earbuds|speakers|newoutput [--light-only]\n".utf8))
                exit(2)
            }
            do {
                try PaneRenderer.render(tab, to: URL(fileURLWithPath: arguments[i + 2]),
                                        scenario: argument(after: "--scenario") ?? "earbuds",
                                        lightOnly: arguments.contains("--light-only"))
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("render failed: \(error)\n".utf8))
                exit(1)
            }
        }
        if let i = arguments.firstIndex(of: "--render-panel") {
            _ = NSApplication.shared
            guard i + 1 < arguments.count else {
                FileHandle.standardError.write(Data("usage: --render-panel <png> --scenario <demo> [--light-only]\n".utf8))
                exit(2)
            }
            do {
                try PaneRenderer.renderPanel(to: URL(fileURLWithPath: arguments[i + 1]),
                                             scenario: argument(after: "--scenario") ?? "speakers",
                                             lightOnly: arguments.contains("--light-only"))
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("render failed: \(error)\n".utf8))
                exit(1)
            }
        }
        // Test hook: freezes the main thread after a few seconds, to exercise the watchdog.
        if let seconds = argument(after: "--simulate-hang").flatMap(Double.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { while true { sleep(60) } }
        }
        if arguments.contains("--hang-stopped") {
            _ = NSApplication.shared
            showHangStoppedMessage()
            exit(0)
        }
        AuriculaApplication.main()
    }
}

struct AuriculaApplication: App {
    /// `--demo <scenario>` runs the app on demonstration data: no audio, Bluetooth or saved settings.
    @StateObject private var model = argument(after: "--demo").map { AppModel.demo(scenario: $0) }
        ?? AppModel(live: true, safeMode: arguments.contains("--safe-mode"))

    var body: some Scene {
        MenuBarExtra {
            SoundPanel(model: model)
        } label: {
            BarIcon(model: model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(model: model)
        }
    }
}
