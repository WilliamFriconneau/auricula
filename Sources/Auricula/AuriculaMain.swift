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
    }
}
