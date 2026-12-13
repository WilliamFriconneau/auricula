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
        if arguments.contains("--render-quick") || arguments.contains("--render-tab") {
            _ = NSApplication.shared
            let scenario = argument(after: "--scenario") ?? "earbuds"
            let lightOnly = arguments.contains("--light-only")
            do {
                if let path = argument(after: "--render-quick") {
                    try MenuRenderer.renderQuick(to: URL(fileURLWithPath: path), scenario: scenario, lightOnly: lightOnly)
                } else if let name = argument(after: "--render-tab"),
                          let i = arguments.firstIndex(of: "--render-tab"), i + 2 < arguments.count,
                          let tab = SettingsTab(rawValue: name) {
                    try MenuRenderer.renderTab(tab, to: URL(fileURLWithPath: arguments[i + 2]), scenario: scenario, lightOnly: lightOnly)
                } else {
                    FileHandle.standardError.write(Data("usage: --render-tab casques|limiteur|micro|ecouteurs|apropos <png> --scenario earbuds|speakers|newoutput [--light-only]\n".utf8))
                    exit(2)
                }
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("render failed: \(error)\n".utf8))
                exit(1)
            }
        }
        AuriculaApplication.main()
    }
}

struct AuriculaApplication: App {
    @StateObject private var model = AppModel(live: true, safeMode: arguments.contains("--safe-mode"))

    var body: some Scene {
        MenuBarExtra {
            QuickSettingsView(model: model)
        } label: {
            Image(systemName: "headphones")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(model: model)
        }
    }
}
