// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit

/// The window of a `MenuBarExtra` grows with its content but can keep its height when the
/// content shrinks, leaving blank bands. This keeps the window exactly as tall as the panel.
struct PanelWindowFit: NSViewRepresentable {
    /// The window frame for a content height, keeping the top edge under the menu bar.
    static func fitted(_ frame: NSRect, height: CGFloat) -> NSRect {
        NSRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
    }

    final class Probe: NSView {
        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            fit()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            fit()
        }

        func fit() {
            // After the current layout pass: resizing inside it would be ignored.
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window else { return }
                let height = window.frameRect(forContentRect: NSRect(origin: .zero, size: self.bounds.size)).height
                guard height > 0, abs(window.frame.height - height) > 0.5 else { return }
                window.setFrame(PanelWindowFit.fitted(window.frame, height: height), display: true)
            }
        }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) { view.fit() }
}
