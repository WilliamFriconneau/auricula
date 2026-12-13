// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI

/// Renders the real views to PNG files (used for validation and documentation; they are renders,
/// not screen captures). Uses fixed demonstration data and touches no audio or Bluetooth device.
@MainActor
public enum MenuRenderer {
    public static let scenarios = ["earbuds", "speakers", "newoutput"]

    /// Renders the quick settings (light to `url`, dark to the same name with `.dark.png`).
    public static func renderQuick(to url: URL, scenario: String, lightOnly: Bool = false) throws {
        try renderBoth(to: url, lightOnly: lightOnly) { _ in QuickSettingsView(model: AppModel.demo(scenario: scenario)) }
    }

    /// Renders one Settings tab (light to `url`, dark to the same name with `.dark.png`).
    public static func renderTab(_ tab: SettingsTab, to url: URL, scenario: String, lightOnly: Bool = false) throws {
        try renderBoth(to: url, lightOnly: lightOnly) { _ in SettingsView(model: AppModel.demo(scenario: scenario), initialTab: tab) }
    }

    private static func renderBoth<V: View>(to url: URL, lightOnly: Bool, _ make: (Bool) -> V) throws {
        try render(make(false), to: url, dark: false)
        if lightOnly { return }
        let darkURL = url.deletingPathExtension().appendingPathExtension("dark.png")
        try render(make(true), to: darkURL, dark: true)
    }

    private static func render<V: View>(_ view: V, to url: URL, dark: Bool) throws {
        // A render shows the whole page, without the height limit used in the app.
        PageHeight.unlimited = true
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view.environment(\.colorScheme, dark ? .dark : .light))
        host.appearance = appearance
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        window.contentView = host
        // Let the content measure itself (scrolling pages fit their content up to a maximum height),
        // then size the window to the final layout.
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
