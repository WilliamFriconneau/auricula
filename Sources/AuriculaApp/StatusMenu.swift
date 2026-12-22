// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
import AuriculaCore

/// The menu of the menu bar extra: a standard macOS menu drawn by the system. It holds what is
/// changed often; the exact level and everything else are in `SettingsView`.
public struct StatusMenu: View {
    @ObservedObject var model: AppModel

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        Section(model.output?.name ?? Loc.t("No output device")) {
            if let status { Text(status) }
            Toggle(Loc.t("Limiter"), isOn: limiterOn).disabled(limited == nil)
            levelMenu
        }
        if case .question(let known) = model.activeState {
            Section(Loc.t("Is this a headphone?")) {
                Button(Loc.t("Mark as Headphone")) { model.answer(known.key, isHeadphone: true) }
                Button(Loc.t("Not a Headphone")) { model.answer(known.key, isHeadphone: false) }
            }
        }
        Section(Loc.t("Microphone")) {
            Toggle(Loc.t("Block Headset Microphone"), isOn: model.binding(\.blockHeadsetMic))
                .disabled(!model.headsetMicPresent)
            if !model.headsetMicPresent { Text(Loc.t("No headset connected")) }
        }
        Divider()
        Button(Loc.t("About Auricula")) { AboutPanel.show() }
        SettingsMenuItem()
        Divider()
        Button(Loc.t("Quit Auricula")) { AppControl.quit() }
            .keyboardShortcut("q", modifiers: .command)
    }

    // MARK: Limiter

    private var limited: KnownOutput? {
        if case .limited(let known) = model.activeState { return known }
        return nil
    }

    /// Why the limiter is unavailable, when it is.
    private var status: String? {
        switch model.activeState {
        case .limited, .noOutput: return nil
        case .question: return Loc.t("No limit on this output")
        case .noLimit:
            let never = model.activeKnown.map { !$0.canBeHeadphone } ?? false
            return never ? Loc.t("Speakers: never limited") : Loc.t("No limit on this output")
        }
    }

    private var limiterOn: Binding<Bool> {
        Binding(get: { limited?.limiterEnabled ?? false },
                set: { on in if let limited { model.setLimiter(limited.key, on) } })
    }

    /// The submenu always opens; its values are dimmed when there is nothing to limit.
    private var levelMenu: some View {
        let target = limited?.targetDB
        let title = target.map { Loc.t("Maximum Level: %@", Loc.decibels($0)) } ?? Loc.t("Maximum Level")
        return Menu(title) {
            ForEach(LevelMenu.groups(current: target), id: \.category) { group in
                Section(group.category.title) {
                    ForEach(group.levels, id: \.self) { level in
                        Toggle(Loc.decibels(Double(level)), isOn: Binding(
                            get: { target.map(LevelMenu.selected) == level },
                            set: { _ in if let limited { model.setTarget(limited.key, Double(level)) } }))
                    }
                }
            }
            .disabled(!(limited?.limiterEnabled ?? false))
        }
    }
}

/// "Settings…", ⌘, : opens the app's Settings window in front.
private struct SettingsMenuItem: View {
    var body: some View {
        if #available(macOS 14.0, *) { Current() } else { Legacy() }
    }

    @available(macOS 14.0, *)
    private struct Current: View {
        @Environment(\.openSettings) private var openSettings
        var body: some View {
            Button(Loc.t("Settings…")) {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }

    /// macOS 13 has no public action to open the Settings scene.
    private struct Legacy: View {
        var body: some View {
            Button(Loc.t("Settings…")) {
                NSApp.activate(ignoringOtherApps: true)
                if !NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) {
                    NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
                }
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }
}

/// The standard About panel, with the licence, the protocol credit and the project link.
@MainActor
enum AboutPanel {
    private static let repository = "https://github.com/WilliamFriconneau/auricula"

    static func show() {
        let centred = NSMutableParagraphStyle()
        centred.alignment = .center
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: centred,
        ]
        let credits = NSMutableAttributedString(
            string: Loc.t("Licence: %@", "GPL-3.0-or-later") + "\n"
                + Loc.t("Earbuds protocol: %@", "AirReps Studio (MIT)") + "\n",
            attributes: base)
        var link = base
        link[.link] = URL(string: repository)
        credits.append(NSAttributedString(string: Loc.t("Source code on GitHub"), attributes: link))
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: credits,
            .applicationVersion: AuriculaInfo.version,
            NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "",
        ])
    }
}
