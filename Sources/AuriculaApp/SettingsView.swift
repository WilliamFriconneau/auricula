// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
import AuriculaCore

public enum SettingsTab: String, CaseIterable, Identifiable {
    case casques, limiteur, micro, ecouteurs, apropos
    public var id: String { rawValue }

    var title: String {
        switch self {
        case .casques: return Loc.t("Headphones")
        case .limiteur: return Loc.t("Limiter")
        case .micro: return Loc.t("Microphone")
        case .ecouteurs: return Loc.t("Earbuds")
        case .apropos: return Loc.t("About")
        }
    }

    var symbol: String {
        let s: String
        switch self {
        case .casques: s = "headphones"
        case .limiteur: s = "ear"
        case .micro: s = "mic"
        case .ecouteurs: s = "airpods"
        case .apropos: s = "info"
        }
        return s
    }

    var chip: Theme.Chip {
        switch self {
        case .casques: return .coral
        case .limiteur: return .green
        case .micro: return .violet
        case .ecouteurs: return .blue
        case .apropos: return .gray
        }
    }
}

/// Scrolls its content, but takes the height of the content when it fits (up to `maxHeight`).
enum PageHeight { static var unlimited = false }

struct FitScroll<Content: View>: View {
    /// Maximum height of a page in the app. The renderer lifts it to show a whole page.
    static var maxHeight: CGFloat { PageHeight.unlimited ? 4000 : 560 }
    @State private var measured: CGFloat = 0
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            content()
                .background(GeometryReader { geo in
                    Color.clear.preference(key: ContentHeightKey.self, value: geo.size.height)
                })
        }
        .onPreferenceChange(ContentHeightKey.self) { measured = $0 }
        .frame(height: measured > 0 ? min(measured, FitScroll.maxHeight) : FitScroll.maxHeight)
    }
}

private struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// The Settings window (⌘,): a centred tab bar of icon pills, then one page per tab.
/// The height follows the page, up to `FitScroll.maxHeight`; a longer page scrolls.
public struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var headphones: HeadphoneController
    @State private var tab: SettingsTab
    @Environment(\.colorScheme) private var scheme

    public static let width: CGFloat = 620

    public init(model: AppModel, initialTab: SettingsTab = .casques) {
        self.model = model
        headphones = model.headphones
        _tab = State(initialValue: initialTab)
    }

    private var t: Theme { Theme(scheme) }

    public var body: some View {
        VStack(spacing: 0) {
            tabBar
            Rectangle().fill(t.divider).frame(height: 1)
            FitScroll {
                page
                    .padding(.horizontal, 20)
                    .padding(.top, 16).padding(.bottom, 20)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .id(tab)
        }
        .frame(width: SettingsView.width)
        .themed()
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(SettingsTab.allCases) { item in
                let on = tab == item
                Button { tab = item } label: {
                    HStack(spacing: 7) {
                        IconChip(symbol: item.symbol, kind: item.chip, size: Layout.rowChip, muted: !on)
                        // The bold title is laid out invisibly so the tab keeps its width when selected.
                        ZStack {
                            Text(item.title).font(Fonts.font(12.5, .semibold)).hidden()
                            Text(item.title).font(Fonts.font(12.5, on ? .semibold : .medium))
                        }
                        .lineLimit(1).fixedSize()
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .foregroundColor(on ? t.text : t.secondary)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? t.selectedFill : Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(on ? t.selectedBorder : Color.clear, lineWidth: 1))
                    .shadow(color: on ? t.cardShadow : .clear, radius: 2, y: 1)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    @ViewBuilder private var page: some View {
        switch tab {
        case .casques: HeadphonesPage(model: model)
        case .limiteur: LimiterPage(model: model)
        case .micro: MicPage(model: model)
        case .ecouteurs: EarbudsPage(controller: headphones)
        case .apropos: AboutPage()
        }
    }
}

// MARK: - Headphones

private struct HeadphonesPage: View {
    @ObservedObject var model: AppModel
    @State private var forgetting: KnownOutput?
    @Environment(\.colorScheme) private var scheme
    private var t: Theme { Theme(scheme) }

    private var sorted: [KnownOutput] {
        model.store.outputs.sorted {
            let a = $0.key == model.outputKey, b = $1.key == model.outputKey
            if a != b { return a }
            return $0.lastSeen > $1.lastSeen
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.cardSpacing) {
            if sorted.isEmpty {
                Card { Text(Loc.t("No output seen yet")).font(Fonts.font(13)).foregroundColor(t.secondary) }
            }
            ForEach(sorted) { out in row(out) }
        }
        .alert(Loc.t("Forget this output?"), isPresented: Binding(get: { forgetting != nil },
                                                                   set: { if !$0 { forgetting = nil } }),
               presenting: forgetting) { out in
            Button(Loc.t("Forget"), role: .destructive) { model.forget(out.key) }
            Button(Loc.t("Cancel"), role: .cancel) {}
        } message: { _ in
            Text(Loc.t("It will come back as a new output the next time it is connected."))
        }
    }

    private func row(_ out: KnownOutput) -> some View {
        let current = out.key == model.outputKey
        let ticked = out.isHeadphone && out.canBeHeadphone
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: Layout.chipGap) {
                    IconChip(symbol: out.symbol, kind: out.chipKind, size: Layout.headerChip)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            NameText(name: out.displayName, size: 13.5, weight: .semibold).lineLimit(1).truncationMode(.middle)
                                .help(out.displayName)
                            if current { Pill(text: Loc.t("Current output")) }
                        }
                        Text(out.kindLine).font(Fonts.font(11.5)).foregroundColor(t.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    if out.canBeHeadphone {
                        Toggle(isOn: Binding(get: { ticked }, set: { model.setHeadphone(out.key, $0) })) {
                            Text(Loc.t("This is a headphone")).font(Fonts.font(12.5)).lineLimit(1).fixedSize()
                        }
                        .toggleStyle(CheckboxStyle())
                        .fixedSize()
                        .help(Loc.t("Only outputs you mark as headphones are ever limited."))
                    } else {
                        Pill(text: Loc.t("Never limited"), symbol: "lock.fill")
                            .help(Loc.t("Speakers, screens and virtual outputs are never limited."))
                    }
                    forgetButton(out)
                }
                if ticked {
                    Divider1()
                    HStack(spacing: 10) {
                        Toggle(isOn: Binding(get: { out.limiterEnabled }, set: { model.setLimiter(out.key, $0) })) {
                            Text(Loc.t("Limiter")).font(Fonts.font(12.5, .medium))
                        }
                        .toggleStyle(CoralToggleStyle()).fixedSize()
                        CoralSlider(value: Binding(get: { out.targetDB }, set: { model.setTarget(out.key, $0) }),
                                    range: AudioSettings.targetRange)
                            .disabled(!out.limiterEnabled)
                        Text(Loc.t("%@ dB", String(Int(out.targetDB.rounded()))))
                            .font(Fonts.font(12, .medium)).monospacedDigit().lineLimit(1).fixedSize()
                        RiskBadge(targetDB: out.targetDB).opacity(out.limiterEnabled ? 1 : 0.4)
                    }
                }
            }
        }
    }

    /// Trash button, 24 pt hit area; hidden (but the space is kept) for the current output and for
    /// outputs that are always there.
    @ViewBuilder private func forgetButton(_ out: KnownOutput) -> some View {
        if model.canForget(out.key) {
            Button { forgetting = out } label: {
                Image(systemName: "trash").font(.system(size: 12.5)).foregroundColor(t.secondary)
                    .frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Loc.t("Forget this output"))
        } else {
            Color.clear.frame(width: 24, height: 24)
        }
    }
}

// MARK: - Limiter

private struct LimiterPage: View {
    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var scheme
    private var t: Theme { Theme(scheme) }

    private var sourceLine: String {
        Loc.t("85 dB(A): action level for 8 hours of exposure a day (European directive 2003/10/EC). The dB shown are estimated from the calibration.")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.cardSpacing) {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: Layout.chipGap) {
                        RowTitle(symbol: "ear", kind: .green, title: Loc.t("Limiter mode"),
                                 help: Loc.t("Simple blocks the volume slider and needs no permission; a very loud app can still sound loud. Precise lowers the sound itself and asks for audio access.") + "\n\n" + sourceLine)
                        Spacer(minLength: 8)
                        SegmentedControl(options: [(true, Loc.t("Simple")), (false, Loc.t("Precise"))],
                                         selection: model.binding(\.useVolumeCap))
                    }
                    Text(model.store.global.useVolumeCap ? Loc.t("Blocks the Mac volume slider")
                                                         : Loc.t("Limits the sound itself (audio recording permission)"))
                        .font(Fonts.font(11.5)).foregroundColor(t.secondary)
                    if !LimiterController.signalLimiterAvailable {
                        Text(Loc.t("Precise mode needs macOS 14.2 or later."))
                            .font(Fonts.font(11.5)).foregroundColor(t.risk(.loud))
                    }
                }
            }
            Card {
                HStack(spacing: Layout.chipGap) {
                    RowTitle(symbol: "ear", kind: .green, title: Loc.t("Real volume at 100%"),
                             help: Loc.t("The level your headphones reach at full volume. Leave 100 dB if you do not know."))
                    Spacer(minLength: 8)
                    Text(Loc.t("%@ dB", String(Int(model.store.global.calibratedMaxDB))))
                        .font(Fonts.font(13, .medium)).monospacedDigit().lineLimit(1).fixedSize()
                    StepperControl(value: model.binding(\.calibratedMaxDB), range: AudioSettings.calibrationRange)
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    RowTitle(symbol: "ear", kind: .green, title: Loc.t("Limit offered when you tick a headphone"),
                             help: Loc.t("Proposed when you mark an output as a headphone. Each headphone then keeps its own limit."))
                    HStack(spacing: 10) {
                        CoralSlider(value: model.binding(\.defaultTargetDB), range: AudioSettings.targetRange)
                        Text(Loc.t("%@ dB", String(Int(model.store.global.defaultTargetDB.rounded()))))
                            .font(Fonts.font(12, .medium)).monospacedDigit().lineLimit(1).fixedSize()
                        RiskBadge(targetDB: model.store.global.defaultTargetDB)
                    }
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    RowTitle(symbol: "ear", kind: .green, title: Loc.t("Levels"), help: sourceLine)
                    HStack(spacing: 18) {
                        legend(.safe, Loc.t("Moderate ≤ 85 dB"))
                        legend(.loud, Loc.t("High 86–95 dB"))
                        legend(.risky, Loc.t("Dangerous > 95 dB"))
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    /// Static legend entry: a colour dot and its text (not a button).
    private func legend(_ c: RiskCategory, _ text: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(t.risk(c)).frame(width: 9, height: 9)
            Text(text).font(Fonts.font(12)).lineLimit(1).fixedSize()
        }
    }
}

// MARK: - Microphone

private struct MicPage: View {
    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var scheme
    private var t: Theme { Theme(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.cardSpacing) {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle(isOn: model.binding(\.blockHeadsetMic)) {
                        RowTitle(symbol: "mic.slash", kind: .violet, title: Loc.t("Block headset microphone"),
                                 help: Loc.t("Keeps Bluetooth audio in high quality. An app that picks the headset microphone itself can still switch to call mode."),
                                 subtitle: model.headsetMicPresent ? nil : Loc.t("No headset connected"))
                    }
                    .toggleStyle(CoralToggleStyle())
                    .disabled(!model.headsetMicPresent)
                    Divider1()
                    HStack {
                        Text(Loc.t("Current input")).font(Fonts.font(12.5)).foregroundColor(t.secondary)
                        Spacer()
                        Text(model.input?.name ?? Loc.t("No input device")).font(Fonts.font(12.5, .medium))
                            .lineLimit(1).truncationMode(.middle)
                    }
                    if let msg = model.micMessage {
                        Text(msg).font(Fonts.font(11.5)).foregroundColor(t.secondary)
                    }
                }
            }
        }
    }
}

// MARK: - About

private struct AboutPage: View {
    @Environment(\.colorScheme) private var scheme
    private var t: Theme { Theme(scheme) }
    private static let repository = "https://github.com/WilliamFriconneau/auricula"

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.cardSpacing) {
            Card {
                HStack(spacing: 14) {
                    IconChip(symbol: "headphones", kind: .coral, size: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: "Auricula").font(Fonts.font(20, .semibold))
                        Text(Loc.t("Version %@", AuriculaInfo.version)).font(Fonts.font(12.5)).foregroundColor(t.secondary)
                    }
                    Spacer()
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    line("scroll", Loc.t("Licence"), "GPL-3.0")
                    Divider1()
                    line("antenna.radiowaves.left.and.right", Loc.t("Earbuds protocol"), Loc.t("AirReps Studio (MIT)"))
                    Divider1()
                    line("textformat", Loc.t("Font"), Fonts.isGeist ? "Geist (OFL 1.1)" : Loc.t("System font"))
                }
            }
            if let url = URL(string: AboutPage.repository) {
                Link(destination: url) {
                    Text(Loc.t("Source code on GitHub")).font(Fonts.font(12.5, .medium))
                        .foregroundColor(t.coralText).underline()
                }
                .buttonStyle(.plain)
                .padding(.horizontal, Layout.cardPadding)
                .help(Loc.t("Open the project page"))
            }
        }
    }

    private func line(_ symbol: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: Layout.chipGap) {
            IconChip(symbol: symbol, kind: .gray, size: Layout.rowChip)
            Text(title).font(Fonts.font(13)).foregroundColor(t.secondary)
            Spacer()
            Text(value).font(Fonts.font(13, .medium))
        }
    }
}
