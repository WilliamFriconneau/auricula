// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI

/// Renders the real Settings panes to PNG files (used for validation; they are renders, not screen
/// captures: `scripts/capture-ui.sh` takes those). Uses fixed demonstration data and touches no audio
/// or Bluetooth device. The menu is drawn by the system: it cannot be rendered this way.
@MainActor
public enum PaneRenderer {
    /// Renders one Settings pane (light to `url`, dark to the same name with `.dark.png`).
    public static func render(_ tab: SettingsTab, to url: URL, scenario: String, lightOnly: Bool = false,
                              textSize: DynamicTypeSize = .large) throws {
        try renderBoth(to: url, lightOnly: lightOnly, textSize: textSize) {
            let model = AppModel.demo(scenario: scenario)
            // The window paints this background itself; an off-screen view has none.
            // Taller than the tallest inspector of the Outputs pane: at 1400 pt a failed rename,
            // whose row sits low in the form, was cut in the middle of the Connection card, and a
            // render that continues past its frame cannot be judged whole.
            return SettingsPane(tab: tab, model: model, height: tab == .outputs ? 1800 : 700)
                .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    /// Renders the quick level test sheet on a beep, without a sound device: the words, the two
    /// tinted capsules and the "Beep 1 of 6 · 1,000 Hz" line.
    ///
    /// No accessibility text size here: a dynamic type size on an off-screen host renders the very
    /// same image, so a "large text" picture would say something untrue. Large text is its own
    /// batch, for every window at once.
    public static func renderThresholdSheet(to url: URL, scenario: String, lightOnly: Bool = false,
                                            textSize: DynamicTypeSize = .large) throws {
        let model = AppModel.demo(scenario: scenario)
        guard let known = model.store.outputs.first(where: { model.store.proposesThresholdTest($0.key) })
                ?? model.store.outputs.first(where: { $0.isHeadphone }) else {
            throw CocoaError(.featureUnsupported)
        }
        // A fresh sheet for each pass: one instance shared by the light render and the dark one
        // comes out empty the second time, its state already spent. The window paints the sheet's
        // background itself; an off-screen view has none, and dark text would be white on white.
        try renderBoth(to: url, lightOnly: lightOnly, textSize: textSize) {
            AnyView(ThresholdSheet(model: model, output: known, previewBeep: 0)
                .background(Color(nsColor: .windowBackgroundColor)))
        }
    }

    /// Renders the levels popover of the limiter page on its own: the three colours and the five
    /// safe listening times, which the page keeps behind its "?" button.
    public static func renderLevels(to url: URL, lightOnly: Bool = false,
                                    textSize: DynamicTypeSize = .large) throws {
        try renderBoth(to: url, lightOnly: lightOnly, textSize: textSize) {
            // The window paints this background itself; an off-screen view has none.
            LimiterLevels()
                .background(Color(nsColor: .windowBackgroundColor))
        }
    }


    /// The limit scale with a needle in each of its three zones, on the card of the panes. The
    /// needle only appears while sound plays, which an off-screen render has none of: this sheet is
    /// where its contrasts are measured, on the three coloured zones and on the card.
    public static func renderScaleStates(to url: URL, lightOnly: Bool = false) throws {
        try renderBoth(to: url, lightOnly: lightOnly) {
            ScaleStatesProbe()
                .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    /// The three states of the app's switch and the two states of the small button, side by side:
    /// this picture is where the three values of a switch come from, so they can be measured again
    /// instead of being trusted.
    public static func renderSwitchStates(to url: URL, lightOnly: Bool = false) throws {
        try renderBoth(to: url, lightOnly: lightOnly) {
            SwitchStatesProbe()
                .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    /// The level bar filled at three lengths, and nothing else: no number is written anywhere, so
    /// this picture cannot be read as a measurement of the room it was made in. It shows the
    /// contrast between the fill and its track, which no picture of the bar at rest can show.
    public static func renderMeterFill(to url: URL, lightOnly: Bool = false) throws {
        try renderBoth(to: url, lightOnly: lightOnly) {
            MeterFillProbe()
                .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    /// Renders the sound panel itself (light to `url`, dark to the same name with `.dark.png`).
    public static func renderPanel(to url: URL, scenario: String, lightOnly: Bool = false,
                                   textSize: DynamicTypeSize = .large) throws {
        try renderBoth(to: url, lightOnly: lightOnly, textSize: textSize) {
            SoundPanel(model: AppModel.demo(scenario: scenario))
        }
    }

    private static func renderBoth<V: View>(to url: URL, lightOnly: Bool, textSize: DynamicTypeSize = .large,
                                            _ make: () -> V) throws {
        try render(make(), to: url, dark: false, textSize: textSize)
        if lightOnly { return }
        let darkURL = url.deletingPathExtension().appendingPathExtension("dark.png")
        try render(make(), to: darkURL, dark: true, textSize: textSize)
    }

    private static func render<V: View>(_ view: V, to url: URL, dark: Bool,
                                       textSize: DynamicTypeSize = .large) throws {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        // The text size of the system, set on the root view so every pane follows it. `.large` is
        // the default, so a render without the option is the same picture as before. This is what
        // `--text-size` uses to prove that a window really follows the setting: two renders, two
        // different pictures, compared by their fingerprints.
        let host = NSHostingView(rootView: view
            .environment(\.colorScheme, dark ? .dark : .light)
            .environment(\.dynamicTypeSize, textSize))
        host.appearance = appearance
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = appearance
        window.contentView = host
        // A window that is never active draws its controls in their unemphasised state: a switch
        // paints its "on" track grey instead of the accent blue, and a button loses its label
        // contrast. That grey would be a defect of the app. Renders run in a virtual machine, so
        // bringing the window forward costs nothing.
        window.orderFrontRegardless()
        window.makeKey()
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

/// The level bar of the limiter at three lengths, drawn by the view the app uses, and no number
/// anywhere: the fill can be measured against its track, and nobody can read a level in it.
private struct MeterFillProbe: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach([0.25, 0.5, 0.75], id: \.self) { fraction in
                LevelBar(fraction: fraction)
            }
        }
        .padding(20)
        .frame(width: 360, alignment: .leading)
    }
}

/// A card with the switch in its three states and the small button in its two, at the sizes of the
/// app. Nothing here is a demonstration value: the colours come from the code being measured.
private struct SwitchStatesProbe: View {
    @Environment(\.colorScheme) private var colorScheme

    /// The card of the Settings panes, in the app's own greys. Painted here on purpose: a render
    /// that leaves the background white measures contrasts nobody sees, so the card keeps its real
    /// values. Both values are sampled on a real capture of the General pane, the dark one being
    /// #2A2929 rather than the #252525 this probe painted before it was measured.
    private var card: Color {
        colorScheme == .dark
            ? Color(red: 0x2A / 255, green: 0x29 / 255, blue: 0x29 / 255)
            : Color(red: 0xF7 / 255, green: 0xF7 / 255, blue: 0xF7 / 255)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(Loc.t("On"), isOn: .constant(true)).toggleStyle(.auricula)
            Toggle(Loc.t("Off"), isOn: .constant(false)).toggleStyle(.auricula)
            Toggle(Loc.t("Unavailable"), isOn: .constant(false)).toggleStyle(.auricula).disabled(true)
            HStack(spacing: 12) {
                Button(Loc.t("Open Settings…")) {}.buttonStyle(AuriculaSmallButtonStyle())
                Button(Loc.t("Open Settings…")) {}.buttonStyle(AuriculaSmallButtonStyle()).disabled(true)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 420, alignment: .leading)
        .background(card)
    }
}

/// The limit scale with its needle at seven levels, on the card of the panes: 55 dB under the bottom
/// of the scale, 78 dB in the green, 80 dB on the junction between the green and the orange, 85 dB in
/// the orange, 90 dB on the junction between the orange and the red, 95 dB in the red, and 115 dB over
/// the top of it. The two ends show what a level outside the range does: the needle marks the end
/// instead of disappearing.
private struct ScaleStatesProbe: View {
    @Environment(\.colorScheme) private var colorScheme

    private var card: Color {
        colorScheme == .dark
            ? Color(red: 0x2A / 255, green: 0x29 / 255, blue: 0x29 / 255)
            : Color(red: 0xF7 / 255, green: 0xF7 / 255, blue: 0xF7 / 255)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // `RiskScale` is private to the settings file; the picture uses it through the page that
            // owns it, so nothing here redraws a shape of its own.
            ForEach([55.0, 78.0, 80.0, 85.0, 90.0, 95.0, 115.0], id: \.self) { level in
                RiskScaleProbe(levelDB: level)
            }
        }
        .padding(20)
        .frame(width: 420, alignment: .leading)
        .background(card)
    }
}
