// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
import AuriculaCore

/// The panes of the Settings window, in toolbar order.
public enum SettingsTab: String, CaseIterable, Identifiable {
    case casques, limiteur, general, permissions
    public var id: String { rawValue }

    var title: String {
        switch self {
        case .casques: return Loc.t("Outputs")
        case .limiteur: return Loc.t("Limiter")
        case .general: return Loc.t("General")
        case .permissions: return Loc.t("Permissions")
        }
    }

    var symbol: String {
        let s: String
        switch self {
        case .casques: s = "hifispeaker"
        case .limiteur: s = "ear"
        case .general: s = "gearshape"
        case .permissions: s = "hand.raised"
        }
        return s
    }
}

/// The smallest content size of the Settings window: wide enough for three Outputs tiles beside
/// the 320 pt inspector, and at least as tall as the tallest pane at the default text size
/// (General with iCloud sync, French, 788 pt at 540 pt wide; it only gets shorter when wider).
/// At this size no pane is cut, and the window can still grow in both directions.
enum SettingsWindowLayout {
    static let minWidth: CGFloat = OutputsPage.width
    static let minHeight: CGFloat = 788
}

/// The Settings window (⌘,): the system toolbar of panes, which also names the window, and
/// reopens on the last pane used.
public struct SettingsView: View {
    let model: AppModel
    @AppStorage("settings.pane") private var pane: SettingsTab = .casques

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        TabView(selection: $pane) {
            ForEach(SettingsTab.allCases) { tab in
                SettingsPane(tab: tab, model: model, fillsWindow: true)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
        .frame(minWidth: SettingsWindowLayout.minWidth, minHeight: SettingsWindowLayout.minHeight)
        .background(SettingsWindowSetup())
        .tint(AuriculaAccent.color)
        .onAppear {
            // A pane name saved by an earlier version may no longer exist.
            let stored = UserDefaults.standard.string(forKey: "settings.pane")
            if let tab = SettingsTab(rawValue: StoredPane.current(stored)), tab.rawValue != stored { pane = tab }
        }
        // A test asked for from the menu panel: the window shows its sheet as soon as it opens.
        .sheet(item: Binding(get: { model.thresholdRequest },
                             set: { model.thresholdRequest = $0 })) { request in
            // The settings of that output may have moved since the panel asked.
            ThresholdSheet(model: model, output: model.store.output(request.output.key) ?? request.output)
        }
    }
}

/// Makes the Settings window resizable, with a minimum content size that cuts no pane. The
/// SwiftUI Settings scene sizes itself to its content and takes no resizability modifier for a
/// settings window, so the AppKit window is configured when it appears; the panes then fill
/// whatever size the window has.
private struct SettingsWindowSetup: NSViewRepresentable {
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) { view.apply() }

    final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // After the layout pass that attaches and sizes the window.
            DispatchQueue.main.async { [weak self] in self?.apply() }
        }

        func apply() {
            guard let window else { return }
            if !window.styleMask.contains(.resizable) { window.styleMask.insert(.resizable) }
            window.collectionBehavior.insert(.fullScreenPrimary)
            let minimum = NSSize(width: SettingsWindowLayout.minWidth, height: SettingsWindowLayout.minHeight)
            if window.contentMinSize != minimum { window.contentMinSize = minimum }
            let current = window.contentRect(forFrameRect: window.frame).size
            if current.width < minimum.width || current.height < minimum.height {
                window.setContentSize(NSSize(width: max(current.width, minimum.width),
                                             height: max(current.height, minimum.height)))
            }
        }
    }
}

/// One pane: a grouped form, as in System Settings.
struct SettingsPane: View {
    let tab: SettingsTab
    let model: AppModel
    /// Height of the scrolling pane; the renders pass a taller one to show them whole.
    var height: CGFloat = 520
    /// True in the Settings window: the pane fills the window and follows every resize. The
    /// renders keep the accepted widths and heights, so their pictures do not move.
    var fillsWindow: Bool = false

    private static let width: CGFloat = 540

    @ViewBuilder private var pane: some View {
        switch tab {
        // Grows with the outputs and the earbuds: the tiles and the inspector scroll inside it.
        case .casques: OutputsPage(model: model).formStyle(.grouped)
        case .limiteur: LimiterPage(model: model).formStyle(.grouped)
        case .general: GeneralPage(model: model).formStyle(.grouped)
        case .permissions: PermissionsPage(model: model).formStyle(.grouped)
        }
    }

    var body: some View {
        Group {
            if fillsWindow {
                pane.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if tab == .casques {
                pane.frame(width: OutputsPage.width, height: height)
            } else {
                pane.frame(width: Self.width).fixedSize(horizontal: false, vertical: true)
            }
        }
        // An on switch must be readable as on, even on a Mac whose accent colour is a grey: the
        // app draws its own switch, whose three states are measured (see AuriculaSwitchStyle).
        .toggleStyle(.auricula)
    }
}

struct RiskLabel: View {
    let risk: RiskCategory
    let text: String

    var body: some View {
        Label { Text(text) } icon: { Image(systemName: risk.symbol).foregroundStyle(risk.color) }
    }
}

// MARK: - Limiter

/// The risk zones of the limit scale, in proportion to the slider below them, and the two values
/// where the zones change: the colours alone coded nothing readable, so they carry their numbers.
///
/// The level has a needle of its own when `levelDB` says it: the level is then read from a place and
/// a shape, not from a colour, and the level bar below keeps its blue. The needle is drawn inside the
/// zones in #262626, the ink of the text, the one tone that clears 3:1 on the green, the orange and
/// the red in both appearances; its head sits above them on the card in the colour of the text of the
/// appearance. A single ink could not do both: on the dark card the app's light blue #5EACFF reads
/// 1,18:1 on the green zone, and a white needle 2,02:1 there.
///
/// The needle is clamped to the ends of the scale: a level under 60 dB marks the left end, a level
/// over 110 dB the right one, so a level outside the range never looks like a missing reading. The
/// sheet shows a junction and both ends for that reason.
///
/// The two numbers under the zones take #707070 in the light appearance: the secondary grey measured
/// (124,124,124) there, 3,90:1 for 11 px of capitals, under the 4,5:1 that text this size needs, and
/// #707070 holds 4,62:1. In the dark appearance the secondary grey already holds 5,65:1.
///
/// Measured on the sheet `Auricula --render-scale` paints on the card of the panes, in #262626: the
/// needle reads 6,82, 6,55 and 4,24:1 on the green, the orange and the red in the light appearance,
/// 7,49, 6,78 and 4,41:1 in the dark one, and its head 14,13:1 on the light card and 10,78:1 on the
/// dark one, every one of them above the 3:1 a graphic that carries a value needs.
private struct RiskScale: View {
    var levelDB: Double?

    @Environment(\.colorScheme) private var colorScheme

    /// The ink of the needle inside the coloured zones: #262626, the ink of the text rather than a
    /// pure black that the app uses nowhere else, and it keeps 4,24:1 on the worst zone, the red.
    private static let needleInk = Color(red: 0x26 / 255, green: 0x26 / 255, blue: 0x26 / 255)

    /// The grey of the two numbers, chosen by measure: the secondary grey of the light appearance
    /// reads 3,90:1 on the card, under the 4,5:1 this size of text needs.
    private var numberColour: Color {
        colorScheme == .dark ? Color.secondary : Color(red: 0x70 / 255, green: 0x70 / 255, blue: 0x70 / 255)
    }

    var body: some View {
        let range = AudioSettings.targetRange
        let span = range.upperBound - range.lowerBound
        VStack(alignment: .leading, spacing: 2) {
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 2) {
                        RiskCategory.safe.color.frame(width: geometry.size.width * (80 - range.lowerBound) / span)
                        RiskCategory.loud.color.frame(width: geometry.size.width * 10 / span)
                        RiskCategory.risky.color
                    }
                    .clipShape(RoundedRectangle(cornerRadius: LimiterTrack.radius))
                    if let levelDB {
                        let clamped = min(max(levelDB, range.lowerBound), range.upperBound)
                        let x = geometry.size.width * (clamped - range.lowerBound) / span
                        // 2 pt and not 1,5: at two pixels per point a 4 px bar and a 14 px triangle
                        // both fall on a pixel boundary, so the head sits exactly on the bar instead
                        // of half a pixel to the left of it.
                        Rectangle()
                            .fill(Self.needleInk)
                            .frame(width: 2, height: 8)
                            .offset(x: x - 1)
                        // A shape, not a symbol: a symbol would need a point size of its own, and a
                        // window that pins one ignores the text size of the system.
                        NeedleHead()
                            .fill(Color.primary)
                            .frame(width: 7, height: 5)
                            .offset(x: x - 3.5, y: -5)
                    }
                }
            }
            .frame(height: 8)
            GeometryReader { geometry in
                let x80 = geometry.size.width * (80 - range.lowerBound) / span
                let x90 = geometry.size.width * (90 - range.lowerBound) / span
                ZStack(alignment: .topLeading) {
                    Text(Loc.decibels(80)).offset(x: x80 - 10)
                    Text(Loc.decibels(90)).offset(x: x90 - 10)
                }
                .font(.caption2).foregroundStyle(numberColour)
            }
            .frame(height: 12)
        }
        .accessibilityHidden(true)
    }
}

/// The head of the level needle: a small triangle pointing down, drawn as a shape so that nothing
/// here depends on a font.
private struct NeedleHead: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// The limit scale on its own, at a given level: the render sheet measures the needle on it, and
/// nothing else in the app draws a second scale.
struct RiskScaleProbe: View {
    var levelDB: Double?

    var body: some View { RiskScale(levelDB: levelDB) }
}

/// One of the two limiter modes, as a card that says what it does.
private struct ModeCard: View {
    let title: String
    let detail: String
    let symbol: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.title).foregroundStyle(selected ? AuriculaAccent.hintButton : Color.secondary)
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(Color.primary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(RoundedRectangle(cornerRadius: 12)
            // The accent of the app, not the system one: on the dark card the system blue measures
            // 3,48:1 where this pair holds 5,82:1, and one card should not carry three blues. The
            // border carries the state, so it is drawn in the blue that is measured.
            .strokeBorder(selected ? AuriculaAccent.hintButton : Color.secondary.opacity(0.3),
                          lineWidth: selected ? 2 : 1))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct LimiterPage: View {
    @ObservedObject var model: AppModel
    @State private var showsLevels = false

    var body: some View {
        let value = model.sharedTarget.wrappedValue.rounded()
        let risk = LimiterDisplay.riskCategory(targetDB: value)
        let precise = LimiterController.signalLimiterAvailable
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(Loc.t("Shared limit")).font(.headline)
                        Spacer()
                        // The pane tints its switches blue, and a borderless button inherits that
                        // tint: without the colour on the symbol itself, the "?" turned from the
                        // grey it was reviewed in to the blue of the switches. It opens a note,
                        // it is not a switch, so it keeps the secondary grey.
                        Button { showsLevels = true } label: {
                            Image(systemName: "questionmark.circle").foregroundStyle(Color.secondary)
                        }
                        .buttonStyle(.borderless)
                        .help(Loc.t("Levels"))
                        .accessibilityLabel(Loc.t("Levels"))
                        .popover(isPresented: $showsLevels) { LimiterLevels() }
                    }
                    Text(Loc.decibels(value)).font(.title.bold()).monospacedDigit()
                    // The scale carries the level as well as the zones, so it follows the sound.
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        RiskScale(levelDB: model.liveLevelDB())
                    }
                    Slider(value: Binding(get: { value }, set: { model.sharedTarget.wrappedValue = $0.rounded() }),
                           in: AudioSettings.targetRange) { Text(Loc.t("Shared limit")) }
                        .labelsHidden()
                        .accessibilityValue("\(Loc.decibels(value)), \(risk.title)")
                    RiskLabel(risk: risk, text: risk.title)
                    // This sentence explains the limit of the card, not the bar under it: it sits
                    // with the limit, and at the size of the other notes.
                    Text(Loc.t("For headphones without their own limit."))
                        .font(.footnote).foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        LevelMeter(levelDB: model.liveLevelDB())
                    }
                    if model.liveLevelDB() == nil {
                        Text(Loc.t("Only while sound plays."))
                            .font(.footnote).foregroundStyle(Color.primary)
                    }
                    Text(Loc.t("Estimate, not a measurement: it does not guarantee your hearing is protected."))
                        .font(.footnote).foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section {
                HStack(spacing: 10) {
                    ModeCard(title: Loc.t("Simple"), detail: Loc.t("Stops the volume slider"), symbol: "lock",
                             selected: model.store.global.useVolumeCap || !precise) {
                        model.binding(\.useVolumeCap).wrappedValue = true
                    }
                    ModeCard(title: Loc.t("Precise"), detail: Loc.t("Lowers the sound itself"), symbol: "waveform",
                             selected: !model.store.global.useVolumeCap && precise) {
                        model.binding(\.useVolumeCap).wrappedValue = false
                    }
                    .disabled(!precise)
                }
                if !precise {
                    Label(Loc.t("Precise mode needs macOS 14.2 or later."), systemImage: "exclamationmark.triangle")
                }
            } header: {
                Text(Loc.t("Limiter mode"))
            } footer: {
                Text(Loc.t("Simple needs no permission; Precise asks for audio access.")).foregroundStyle(Color.primary)
            }
        }
    }

}

/// The "?" popover of the limiter page: the three colours and the five safe listening times. It is
/// also rendered on its own, so the captures show the five bars and not only the page.
struct LimiterLevels: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RiskLabel(risk: .safe, text: Loc.t("Moderate ≤ 80 dB"))
            RiskLabel(risk: .loud, text: Loc.t("High 81–90 dB"))
            RiskLabel(risk: .risky, text: Loc.t("Dangerous > 90 dB"))
            Text(Loc.t("Safe listening time per week")).font(.subheadline)
            SafeListeningChart()
            Text(Loc.t("Bar length follows the time, and the shortest is enlarged to stay visible."))
                .foregroundStyle(Color.primary)
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
            Text(Loc.t("Colors are Auricula’s choice, not a WHO rule.")).foregroundStyle(Color.primary)
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
            // Body size and left aligned like the lines above: as a titled link it was the largest
            // text of the bubble and read as a heading. The label is a Text of its own, so the font
            // really lands on it: set on the link alone, it came out one pixel taller than the notes.
            Link(destination: URL(string: "https://www.who.int/news-room/questions-and-answers/item/deafness-and-hearing-loss-safe-listening")!) {
                Text(Loc.t("Source: World Health Organization, 6 March 2026"))
                    .font(.footnote)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(width: 320)
    }
}

/// The level right now, drawn instead of written: a bar that fills as the sound rises, empty
/// when nothing plays. The number stays for anyone who wants it.
private struct LevelMeter: View {
    let levelDB: Double?

    var body: some View {
        let range = AudioSettings.targetRange
        let span = range.upperBound - range.lowerBound
        let fraction = levelDB.map { min(1, max(0, ($0 - range.lowerBound) / span)) } ?? 0
        VStack(alignment: .leading, spacing: 5) {
            // The label sits above its bar, never under it: under, it read as a caption of the
            // slider below, and the bar read as a second volume slider.
            HStack(spacing: 6) {
                Text(Loc.t("Level now (estimate)"))
                    .font(.footnote)
                    .foregroundStyle(Color.primary)
                Spacer(minLength: 0)
                Text(levelDB.map { Loc.decibels($0.rounded()) } ?? "–")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
            }
            LevelBar(fraction: fraction)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Loc.t("Level now (estimate)"))
        .accessibilityValue(levelDB.map { Loc.decibels($0.rounded()) } ?? Loc.t("Only while sound plays."))
    }
}

/// The bar itself: the grey track of the page, and the fill of the moment on top of it. Shared by
/// the meter and by the render probe that shows the fill, so the picture and the app draw one
/// object instead of two that look alike.
struct LevelBar: View {
    /// How much of the bar is filled, from 0 to 1. Zero is the state of the app when nothing plays.
    let fraction: Double
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // At rest the bar is the same empty track as the five bars of the listening
                // times, no outline: a frame around emptiness was the most contrasted line of
                // the card, and its interior read as a track in the dark appearance only.
                RoundedRectangle(cornerRadius: LimiterTrack.radius).fill(LimiterTrack.colour(colorScheme))
                RoundedRectangle(cornerRadius: LimiterTrack.radius).fill(AuriculaAccent.levelFill)
                    .frame(width: max(0, geometry.size.width * fraction))
            }
        }
        .frame(height: 6)
    }
}

/// The grey of an empty track, shared by the level meter, the five safe listening bars and the
/// slider's own track: one grey per appearance, #DFDFDF in the light one and #3A3A3A in the dark
/// one, sampled from the native slider track so that a full and an empty bar read as one object.
/// Fixed values on purpose: the semantic fills (quaternary, primary, secondaryLabel) resolve to the
/// wrong grey in an off-screen render.
private enum LimiterTrack {
    /// The corner of every bar of the page: the native slider track draws 1,5 pt, so the scale, the
    /// meter and the five listening bars take the same, instead of three radii on one card.
    static let radius: CGFloat = 1.5

    /// The two values the native cursor track draws on the captures of the page, (223, 223, 223) in
    /// the light appearance and (58, 58, 58) in the dark one: the level bar at rest, the five
    /// listening times and the cursor's own empty track are then one object, with no outline. A
    /// track at 1,24:1 on the card in the light appearance and 1,35:1 in the dark one is a track;
    /// the frame that used to surround it measured 4,62:1 and drew the eye to emptiness.
    static func colour(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0x3A / 255, green: 0x3A / 255, blue: 0x3A / 255)
            : Color(red: 0xDF / 255, green: 0xDF / 255, blue: 0xDF / 255)
    }
}

/// The WHO safe listening times as bars, one per level: the quieter you listen, the longer the
/// bar, and the length is proportional to the time. A square-root scale was tried first and
/// rejected: it gave 20 minutes 9 % of the 40-hour bar while it is less than 1 % of
/// it, which misstates the risk. Only the shortest bar is enlarged, to the floor below, and the
/// popover says so in one line.
private struct SafeListeningChart: View {
    private static let entries: [(db: Int, hours: Double, label: String)] = [
        (80, 40, "40 h"), (85, 12.5, "12 h 30"), (90, 4, "4 h"), (95, 1.25, "1 h 15"), (100, 1.0 / 3, "20 min"),
    ]

    /// Shortest a bar may get, so that 20 minutes still shows. Kept at 3 points on purpose: a
    /// larger floor would draw 20 minutes and 1 h 15 the same length, which would lie again.
    private static let floorWidth: CGFloat = 3

    @Environment(\.colorScheme) private var colorScheme

    /// A discreet track, and fills that stand out from it. The colours of the limiter's own scale
    /// were too pale on a track: the red of 20 minutes measured 1,01:1, which leaves only the hue
    /// and disappears in greyscale or in print. These are the high-contrast variants of Apple's
    /// palette, measured on the captures: track 1,24:1 on the card in the light appearance and
    /// 1,35:1 in the dark one; fills 3,30, 3,96 and 4,04:1 on that track in light, 5,63, 5,53
    /// and 3,34:1 in dark. The track is the one of the level meter, so the page draws one object.
    private var trackColour: Color { LimiterTrack.colour(colorScheme) }

    private static func hex(_ r: Int, _ g: Int, _ b: Int) -> Color {
        Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
    }

    private func barColour(_ db: Int) -> Color {
        switch risk(db) {
        case .safe: return colorScheme == .dark ? Self.hex(0x30, 0xD1, 0x58) : Self.hex(0x24, 0x8A, 0x3D)
        case .loud: return colorScheme == .dark ? Self.hex(0xFF, 0x9F, 0x0A) : Self.hex(0xC9, 0x34, 0x00)
        case .risky: return colorScheme == .dark ? Self.hex(0xFF, 0x45, 0x3A) : Self.hex(0xD7, 0x00, 0x15)
        }
    }

    var body: some View {
        let longest = Self.entries.map(\.hours).max() ?? 1
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Self.entries, id: \.db) { entry in
                HStack(spacing: 8) {
                    Text(Loc.decibels(Double(entry.db)))
                        .font(.caption.monospacedDigit())
                        .frame(width: 44, alignment: .trailing)
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: LimiterTrack.radius).fill(trackColour)
                            RoundedRectangle(cornerRadius: LimiterTrack.radius).fill(barColour(entry.db))
                                .frame(width: max(Self.floorWidth,
                                                  geometry.size.width * entry.hours / longest))
                        }
                    }
                    .frame(height: 6)
                    // Right aligned like the dB column on the other side: then the five times read
                    // as one column instead of a jagged edge.
                    Text(entry.label)
                        .font(.caption)
                        .foregroundStyle(Color.primary)
                        .frame(width: 56, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(Loc.decibels(Double(entry.db))), \(entry.label)")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func risk(_ db: Int) -> RiskCategory {
        LimiterDisplay.riskCategory(targetDB: Double(db))
    }
}

// MARK: - General

private struct UpdateSection: View {
    @ObservedObject var updater: Updater
    var body: some View {
        Section(Loc.t("Updates")) {
            Toggle(Loc.t("Check for updates automatically"),
                   isOn: Binding(get: { updater.checksAutomatically }, set: { updater.checksAutomatically = $0 }))
            Button(Loc.t("Check for Updates…")) { updater.checkNow() }
            Text(Loc.t("An update is installed only when no sound is playing and no microphone is in use."))
                .font(.footnote).foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct GeneralPage: View {
    @ObservedObject var model: AppModel
    var body: some View {
        Form {
            Section(Loc.t("Microphone")) {
                Toggle(isOn: model.binding(\.blockHeadsetMic)) {
                    Text(Loc.t("Block headset microphone"))
                    if !model.headsetMicPresent { Text(Loc.t("No headset connected")).foregroundStyle(Color.primary) }
                }
                .disabled(!model.headsetMicPresent)
                LabeledContent(Loc.t("Current input")) { Text(model.input?.name ?? Loc.t("No input device")).foregroundStyle(Color.primary) }
                if let message = model.micMessage { Text(message).foregroundStyle(Color.primary) }
                Text(Loc.t("Keeps Bluetooth audio in high quality. An app that picks the headset microphone itself can still switch to call mode.")).foregroundStyle(Color.primary)
                    .font(.footnote).foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section(Loc.t("Keyboard")) {
                Toggle(isOn: Binding(get: { model.store.global.keyboardControlForDisplays },
                                     set: { model.toggleKeyboard($0) })) {
                    Text(Loc.t("Keyboard volume keys"))
                    Text(Loc.t("For adjustable displays")).foregroundStyle(Color.primary)
                }
                Toggle(Loc.t("Scroll on the menu bar icon to change the volume"), isOn: model.binding(\.scrollOnIcon))
            }
            SyncSection(model: model)
            if Updater.shared.isAvailable { UpdateSection(updater: .shared) }
            Section(Loc.t("System audio")) {
                LabeledContent(Loc.t("Precise limiter")) { Text(systemAudioState).foregroundStyle(Color.primary) }
                Text(Loc.t("macOS does not let Auricula read this permission: this shows what the limiter is doing."))
                    .font(.footnote).foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var systemAudioState: String {
        switch model.limiterMode {
        case .signalLimiter: return Loc.t("Receiving system audio")
        case .failed, .unprotected: return model.limiterMode.label
        default: return Loc.t("Not in use")
        }
    }

}
