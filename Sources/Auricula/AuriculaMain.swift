// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI
import AuriculaApp

private let arguments = CommandLine.arguments

private func argument(after flag: String) -> String? {
    guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
    return arguments[i + 1]
}

/// The text size of a render, from `--text-size`. Without it a render keeps the system default,
/// which is what the pictures of the product use. The larger sizes exist to prove a window follows
/// the setting: the same view rendered twice must give two different pictures, and two fingerprints.
private func renderedTextSize() -> DynamicTypeSize {
    guard let name = argument(after: "--text-size") else { return .large }
    switch name.lowercased() {
    case "default", "large": return .large
    case "xlarge": return .xLarge
    case "xxlarge": return .xxLarge
    case "xxxlarge": return .xxxLarge
    case "accessibility1": return .accessibility1
    case "accessibility2": return .accessibility2
    case "accessibility3": return .accessibility3
    case "accessibility4": return .accessibility4
    case "accessibility5": return .accessibility5
    default:
        FileHandle.standardError.write(Data(
            "--text-size: large|xLarge|xxLarge|xxxLarge|accessibility1|accessibility2|accessibility3|accessibility4|accessibility5\n".utf8))
        exit(2)
    }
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
                                        lightOnly: arguments.contains("--light-only"),
                                        textSize: renderedTextSize())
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
                                             lightOnly: arguments.contains("--light-only"),
                                             textSize: renderedTextSize())
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("render failed: \(error)\n".utf8))
                exit(1)
            }
        }
        if let i = arguments.firstIndex(of: "--render-sheet") {
            _ = NSApplication.shared
            guard i + 1 < arguments.count else {
                FileHandle.standardError.write(Data("usage: --render-sheet <png> --scenario <demo> [--light-only]\n".utf8))
                exit(2)
            }
            do {
                try PaneRenderer.renderThresholdSheet(to: URL(fileURLWithPath: arguments[i + 1]),
                                                      scenario: argument(after: "--scenario") ?? "earbuds",
                                                      lightOnly: arguments.contains("--light-only"),
                                                      textSize: renderedTextSize())
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("render failed: \(error)\n".utf8))
                exit(1)
            }
        }
        // The limit scale with its needle in each of the three zones.
        if let i = arguments.firstIndex(of: "--render-scale") {
            _ = NSApplication.shared
            guard i + 1 < arguments.count else {
                FileHandle.standardError.write(Data("usage: --render-scale <png> [--light-only]\n".utf8))
                exit(2)
            }
            do {
                try PaneRenderer.renderScaleStates(to: URL(fileURLWithPath: arguments[i + 1]),
                                                   lightOnly: arguments.contains("--light-only"))
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("render failed: \(error)\n".utf8))
                exit(1)
            }
        }
        // The three states of the app's switch, and the small button in its two states.
        if let i = arguments.firstIndex(of: "--render-switches") {
            _ = NSApplication.shared
            guard i + 1 < arguments.count else {
                FileHandle.standardError.write(Data("usage: --render-switches <png> [--light-only]\n".utf8))
                exit(2)
            }
            do {
                try PaneRenderer.renderSwitchStates(to: URL(fileURLWithPath: arguments[i + 1]),
                                                    lightOnly: arguments.contains("--light-only"))
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("render failed: \(error)\n".utf8))
                exit(1)
            }
        }
        // The level bar filled, with no number: the contrast of the fill on its track, measured.
        if let i = arguments.firstIndex(of: "--render-meter") {
            _ = NSApplication.shared
            guard i + 1 < arguments.count else {
                FileHandle.standardError.write(Data("usage: --render-meter <png> [--light-only]\n".utf8))
                exit(2)
            }
            do {
                try PaneRenderer.renderMeterFill(to: URL(fileURLWithPath: arguments[i + 1]),
                                                 lightOnly: arguments.contains("--light-only"))
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("render failed: \(error)\n".utf8))
                exit(1)
            }
        }
        // The levels popover of the limiter page, which the page keeps behind its "?" button.
        if let i = arguments.firstIndex(of: "--render-levels") {
            _ = NSApplication.shared
            guard i + 1 < arguments.count else {
                FileHandle.standardError.write(Data("usage: --render-levels <png> [--light-only]\n".utf8))
                exit(2)
            }
            do {
                try PaneRenderer.renderLevels(to: URL(fileURLWithPath: arguments[i + 1]),
                                              lightOnly: arguments.contains("--light-only"),
                                              textSize: renderedTextSize())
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
        // Capture hook: opens the real Settings window, so a screen capture can show what the
        // controls look like in a key window (an off-screen render draws switches in neutral grey).
        if arguments.contains("--show-settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                if !NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) {
                    _ = NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
                }
                NSApp.activate(ignoringOtherApps: true)
            }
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
