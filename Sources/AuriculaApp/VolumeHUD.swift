// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI
import AuriculaCore

/// What the volume HUD shows at one moment: the same symbol as the menu bar icon (so the two
/// never disagree), the filled part of the bar, and the sentence VoiceOver reads.
public struct VolumeHUDContent: Equatable {
    public var symbol: String
    public var fraction: Double
    public var muted: Bool
    public var speech: String

    public init(symbol: String, fraction: Double, muted: Bool, speech: String) {
        self.symbol = symbol
        self.fraction = fraction
        self.muted = muted
        self.speech = speech
    }
}

/// Draws the volume HUD for changes made outside the panel (volume keys on a DDC/CI screen and
/// scrolling over the menu bar icon), where macOS shows nothing. A borderless, non-activating panel:
/// it never takes the keyboard focus nor the pointer, follows the active space and the full screen,
/// and fades after the last change.
@MainActor
final class VolumeHUDController {
    private var panel: VolumeHUDPanel?
    private var hideWork: DispatchWorkItem?
    private var generation = 0
    private let hold: TimeInterval
    private let fade: TimeInterval

    init(hold: TimeInterval = VolumeHUDPolicy.hold, fade: TimeInterval = VolumeHUDPolicy.fade) {
        self.hold = hold
        self.fade = fade
    }

    func show(_ content: VolumeHUDContent) {
        generation += 1
        let shown = generation
        hideWork?.cancel()
        let panel = panel ?? makePanel()
        if let host = panel.contentView as? NSHostingView<VolumeHUDView> {
            host.rootView = VolumeHUDView(content: content)
        }
        position(panel)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        let work = DispatchWorkItem { [weak self, weak panel] in
            guard let self, let panel else { return }
            self.hide(panel, generation: shown)
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + hold, execute: work)
    }

    private func hide(_ panel: VolumeHUDPanel, generation shown: Int) {
        guard shown == generation else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderOut(nil)
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = fade
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self, weak panel] in
            Task { @MainActor in
                guard let self, let panel, self.generation == shown else { return }
                panel.orderOut(nil)
            }
        })
    }

    private func makePanel() -> VolumeHUDPanel {
        let view = VolumeHUDView(content: VolumeHUDContent(symbol: "speaker.wave.2.fill", fraction: 0.5,
                                                           muted: false, speech: ""))
        let host = NSHostingView(rootView: view)
        let size = NSSize(width: 308, height: 64)
        let panel = VolumeHUDPanel(contentRect: NSRect(origin: .zero, size: size),
                                   styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        // Like the system HUD, a dark glass: white symbol and bar keep their contrast in light mode.
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.contentView = host
        self.panel = panel
        return panel
    }

    private func position(_ panel: NSPanel) {
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) }
            ?? NSScreen.main ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else { return }
        let size = panel.frame.size
        // Top-right, under the menu bar, at the same place as the macOS HUD (measured 2026-12-27:
        // 308 x 64 pt, 32 pt from the right edge, 11 pt under the menu bar).
        let trailing: CGFloat = 32
        let topGap: CGFloat = 11
        panel.setFrameOrigin(NSPoint(x: visible.maxX - size.width - trailing,
                                     y: visible.maxY - topGap - size.height))
    }
}

/// A panel that never becomes key or main: the HUD must not take focus from the app in front.
private final class VolumeHUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// The HUD itself: the menu bar symbol over a horizontal level bar, on the system's HUD glass.
struct VolumeHUDView: View {
    let content: VolumeHUDContent

    var body: some View {
        HStack(spacing: 17) {
            Image(systemName: content.symbol)
                .font(.system(size: 20, weight: .medium)) // not text: fixed HUD glyph
                .foregroundStyle(.white)
                .frame(width: 26, height: 32)
                .accessibilityHidden(true)
            VolumeHUDLevelBar(filled: VolumeHUDPolicy.filledSegments(volume: content.fraction,
                                                                    muted: content.muted))
                .frame(width: 214)
        }
        .padding(.leading, 20)
        .padding(.trailing, 30)
        .frame(width: 308, height: 64)
        .background(VolumeHUDMaterial().clipShape(Capsule()))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.45), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.speech)
    }
}

struct VolumeHUDLevelBar: View {
    let filled: Int

    var body: some View {
        HStack(spacing: 1.5) {
            ForEach(0..<VolumeHUDPolicy.segments, id: \.self) { index in
                Capsule()
                    .fill(Color.white.opacity(index < filled ? 1 : 0.30))
                    .frame(height: 3.5)
            }
        }
    }
}

private struct VolumeHUDMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
