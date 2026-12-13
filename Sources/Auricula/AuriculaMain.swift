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
        if let path = argument(after: "--render-menu") {
            _ = NSApplication.shared
            let base = URL(fileURLWithPath: path)
            do {
                try MenuRenderer.renderPNG(to: base, appearance: .aqua)
                let dark = base.deletingPathExtension().appendingPathExtension("dark.png")
                try MenuRenderer.renderPNG(to: dark, appearance: .darkAqua)
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("render failed: \(error)\n".utf8))
                exit(1)
            }
        }
        if let path = argument(after: "--render-settings") {
            _ = NSApplication.shared
            let base = URL(fileURLWithPath: path)
            do {
                try MenuRenderer.renderSettingsPNG(to: base, appearance: .aqua)
                let dark = base.deletingPathExtension().appendingPathExtension("dark.png")
                try MenuRenderer.renderSettingsPNG(to: dark, appearance: .darkAqua)
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("render failed: \(error)\n".utf8))
                exit(1)
            }
        }
        if let path = argument(after: "--render-speakers") {
            _ = NSApplication.shared
            let base = URL(fileURLWithPath: path)
            do {
                try MenuRenderer.renderSpeakersPNG(to: base, appearance: .aqua)
                let dark = base.deletingPathExtension().appendingPathExtension("dark.png")
                try MenuRenderer.renderSpeakersPNG(to: dark, appearance: .darkAqua)
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("render failed: \(error)\n".utf8))
                exit(1)
            }
        }
        if let path = argument(after: "--render-earbuds") {
            _ = NSApplication.shared
            let base = URL(fileURLWithPath: path)
            do {
                try MenuRenderer.renderEarbudsPNG(to: base, appearance: .aqua)
                let dark = base.deletingPathExtension().appendingPathExtension("dark.png")
                try MenuRenderer.renderEarbudsPNG(to: dark, appearance: .darkAqua)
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
            MenuView(model: model)
        } label: {
            Image(systemName: "headphones")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(model: model)
        }
    }
}
