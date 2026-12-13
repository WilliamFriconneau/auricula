// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI

/// Renders the real views to PNG files (used for documentation; they are renders, not
/// screen captures). Uses fixed demonstration data and touches no audio or Bluetooth device.
@MainActor
public enum MenuRenderer {
    /// Renders the short menu-bar view.
    public static func renderPNG(to url: URL, appearance: NSAppearance.Name = .aqua) throws {
        let model = AppModel.demo()
        let root = MenuView(model: model)
            .background(Color(nsColor: .windowBackgroundColor))
        try render(root, to: url, appearance: appearance)
    }

    /// Renders the Settings window.
    public static func renderSettingsPNG(to url: URL, appearance: NSAppearance.Name = .aqua) throws {
        let model = AppModel.demo()
        let root = SettingsView(model: model)
            .background(Color(nsColor: .windowBackgroundColor))
        try render(root, to: url, appearance: appearance)
    }

    /// Renders the menu with a "speakers" demo (no headphone connected).
    public static func renderSpeakersPNG(to url: URL, appearance: NSAppearance.Name = .aqua) throws {
        let model = AppModel.demoSpeakers()
        let root = MenuView(model: model)
            .background(Color(nsColor: .windowBackgroundColor))
        try render(root, to: url, appearance: appearance)
    }

    /// Renders the Settings window with a 0xAF earbuds demo (detected, menus active).
    public static func renderEarbudsPNG(to url: URL, appearance: NSAppearance.Name = .aqua) throws {
        let model = AppModel.demoEarbuds()
        let root = SettingsView(model: model)
            .background(Color(nsColor: .windowBackgroundColor))
        try render(root, to: url, appearance: appearance)
    }

    private static func render<V: View>(_ view: V, to url: URL, appearance: NSAppearance.Name) throws {
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: appearance)
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        host.display()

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
