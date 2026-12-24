// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI

/// Renders the real Settings panes to PNG files (used for validation; they are renders, not screen
/// captures: `scripts/capture-ui.sh` takes those). Uses fixed demonstration data and touches no audio
/// or Bluetooth device. The menu is drawn by the system: it cannot be rendered this way.
@MainActor
public enum PaneRenderer {
    /// Renders one Settings pane (light to `url`, dark to the same name with `.dark.png`).
    public static func render(_ tab: SettingsTab, to url: URL, scenario: String, lightOnly: Bool = false) throws {
        try renderBoth(to: url, lightOnly: lightOnly) {
            // The window paints this background itself; an off-screen view has none.
            SettingsPane(tab: tab, model: AppModel.demo(scenario: scenario), height: tab == .casques ? 1400 : 700)
                .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    /// Renders the sound panel itself (light to `url`, dark to the same name with `.dark.png`).
    public static func renderPanel(to url: URL, scenario: String, lightOnly: Bool = false) throws {
        try renderBoth(to: url, lightOnly: lightOnly) {
            SoundPanel(model: AppModel.demo(scenario: scenario))
        }
    }

    private static func renderBoth<V: View>(to url: URL, lightOnly: Bool, _ make: () -> V) throws {
        try render(make(), to: url, dark: false)
        if lightOnly { return }
        let darkURL = url.deletingPathExtension().appendingPathExtension("dark.png")
        try render(make(), to: darkURL, dark: true)
    }

    private static func render<V: View>(_ view: V, to url: URL, dark: Bool) throws {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view.environment(\.colorScheme, dark ? .dark : .light))
        host.appearance = appearance
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        window.contentView = host
        // Let the content measure itself, then size the window to the final layout.
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            let fit = host.fittingSize
            host.frame = NSRect(origin: .zero, size: fit)
            window.setContentSize(fit)
        }
        host.layoutSubtreeIfNeeded()
        host.display()
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero, size: size)

        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2),
                                         pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { throw CocoaError(.fileWriteUnknown) }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }
}
