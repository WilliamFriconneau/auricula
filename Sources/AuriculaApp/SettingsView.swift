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
        case .limiteur: s = "gauge.with.needle"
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

/// The Settings window (⌘,): a tab bar of icon pills, then one page per tab.
public struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var headphones: HeadphoneController
    @State private var tab: SettingsTab
    @Environment(\.colorScheme) private var scheme

    public static let size = CGSize(width: 620, height: 460)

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
            ScrollView {
                page
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .frame(width: SettingsView.size.width, height: SettingsView.size.height)
        .themed()
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(SettingsTab.allCases) { item in
                Button { tab = item } label: {
                    HStack(spacing: 7) {
                        IconChip(symbol: item.symbol, kind: item.chip, size: 22)
                        Text(item.title).font(Fonts.font(12.5, .medium)).lineLimit(1).fixedSize()
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .foregroundColor(tab == item ? t.text : t.secondary)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(tab == item ? t.card : Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(tab == item ? t.cardBorder : Color.clear, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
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
        VStack(alignment: .leading, spacing: 10) {
            if sorted.isEmpty {
                Card { Text(Loc.t("No output seen yet")).font(Fonts.font(13)).foregroundColor(t.secondary) }
            }
            ForEach(sorted) { out in row(out) }
        }
    }

    private func row(_ out: KnownOutput) -> some View {
        let active = out.key == model.outputKey
        return Card(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    IconChip(symbol: out.symbol, kind: out.isHeadphone && out.canBeHeadphone ? .coral : .gray, size: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(out.displayName).font(Fonts.font(13.5, .semibold)).lineLimit(1)
                            if active { activeBadge }
                        }
                        Text(out.kindLine).font(Fonts.font(11.5)).foregroundColor(t.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Toggle(isOn: Binding(get: { out.isHeadphone && out.canBeHeadphone },
                                         set: { model.setHeadphone(out.key, $0) })) {
                        Text(Loc.t("This is a headphone")).font(Fonts.font(12.5)).lineLimit(1).fixedSize()
                    }
                    .toggleStyle(CoralToggleStyle())
                    .fixedSize()
                    .disabled(!out.canBeHeadphone)
                    .help(out.canBeHeadphone ? Loc.t("Only outputs you mark as headphones are ever limited.")
                                             : Loc.t("Speakers, screens and virtual outputs are never limited."))
                    Button { model.forget(out.key) } label: {
                        Image(systemName: "trash").font(.system(size: 12)).foregroundColor(t.secondary)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .disabled(active)
                    .opacity(active ? 0.3 : 1)
                    .help(Loc.t("Forget this output"))
                }
                if out.isHeadphone && out.canBeHeadphone {
                    Rectangle().fill(t.divider).frame(height: 1)
                    HStack(spacing: 10) {
                        Toggle(isOn: Binding(get: { out.limiterEnabled }, set: { model.setLimiter(out.key, $0) })) {
                            Text(Loc.t("Limiter")).font(Fonts.font(12.5, .medium))
                        }
                        .toggleStyle(CoralToggleStyle()).fixedSize()
                        CoralSlider(value: Binding(get: { out.targetDB }, set: { model.setTarget(out.key, $0) }),
                                    range: AudioSettings.targetRange)
                            .disabled(!out.limiterEnabled)
                        Text(Loc.t("%@ dB", String(Int(out.targetDB.rounded()))))
                            .font(Fonts.font(12, .medium)).monospacedDigit().frame(width: 46, alignment: .trailing)
                        RiskBadge(targetDB: out.targetDB).opacity(out.limiterEnabled ? 1 : 0.4)
                    }
                }
            }
        }
    }

    private var activeBadge: some View {
        Text(Loc.t("Active"))
            .font(Fonts.font(10.5, .semibold)).foregroundColor(t.coralText)
            .padding(.horizontal, 7).padding(.vertical, 1.5)
            .background(Capsule().fill(t.coralBottom.opacity(0.16)))
            .fixedSize()
    }
}

// MARK: - Limiter

private struct LimiterPage: View {
    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var scheme
    private var t: Theme { Theme(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    cardTitle("slider.horizontal.3", .green, Loc.t("Limiter mode"),
                              help: Loc.t("Simple blocks the volume slider and needs no permission; a very loud app can still sound loud. Precise lowers the sound itself and asks for audio access."))
                    HStack(spacing: 8) {
                        choice(Loc.t("Simple"), selected: model.store.global.useVolumeCap) { model.store.global.useVolumeCap = true }
                        choice(Loc.t("Precise"), selected: !model.store.global.useVolumeCap) { model.store.global.useVolumeCap = false }
                        Spacer()
                    }
                    if !LimiterController.signalLimiterAvailable {
                        Text(Loc.t("Precise mode needs macOS 14.2 or later."))
                            .font(Fonts.font(11.5)).foregroundColor(t.risk(.loud))
                    }
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    cardTitle("gauge.with.needle", .blue, Loc.t("Calibration"),
                              help: Loc.t("The level your headphones reach at full volume. Leave 100 dB if you do not know."))
                    HStack {
                        Text(Loc.t("Full volume ≈ %@ dB", String(Int(model.store.global.calibratedMaxDB))))
                            .font(Fonts.font(13)).monospacedDigit()
                        Spacer()
                        Stepper("", value: model.binding(\.calibratedMaxDB), in: AudioSettings.calibrationRange, step: 1)
                            .labelsHidden()
                    }
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    cardTitle("ear", .coral, Loc.t("Limit for a new headphone"),
                              help: Loc.t("Proposed when you mark an output as a headphone. Each headphone then keeps its own limit."))
                    HStack(spacing: 10) {
                        CoralSlider(value: model.binding(\.defaultTargetDB), range: AudioSettings.targetRange)
                        Text(Loc.t("%@ dB", String(Int(model.store.global.defaultTargetDB.rounded()))))
                            .font(Fonts.font(12, .medium)).monospacedDigit().frame(width: 46, alignment: .trailing)
                        RiskBadge(targetDB: model.store.global.defaultTargetDB)
                    }
                }
            }
            Card {
                HStack(spacing: 10) {
                    Text(Loc.t("Levels")).font(Fonts.font(12.5, .medium))
                    Spacer(minLength: 4)
                    threshold(.safe, Loc.t("Safe ≤ 85 dB"))
                    threshold(.loud, Loc.t("Loud 86–95 dB"))
                    threshold(.risky, Loc.t("Risky > 95 dB"))
                }
            }
        }
    }

    private func cardTitle(_ symbol: String, _ chip: Theme.Chip, _ title: String, help: String) -> some View {
        HStack(spacing: 10) {
            IconChip(symbol: symbol, kind: chip, size: 24)
            Text(title).font(Fonts.font(13.5, .semibold))
            HelpButton(text: help)
            Spacer()
        }
    }

    private func choice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PillButtonStyle(primary: selected))
    }

    private func threshold(_ c: RiskCategory, _ text: String) -> some View {
        Text(text).font(Fonts.font(11.5, .semibold)).foregroundColor(t.risk(c))
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(Capsule().fill(t.risk(c).opacity(0.16)))
            .fixedSize()
    }
}

// MARK: - Microphone

private struct MicPage: View {
    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var scheme
    private var t: Theme { Theme(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle(isOn: model.binding(\.blockHeadsetMic)) {
                        HStack(spacing: 10) {
                            IconChip(symbol: "mic.slash", kind: .violet, size: 26)
                            Text(Loc.t("Never use the headset microphone")).font(Fonts.font(13.5, .semibold))
                            HelpButton(text: Loc.t("Keeps Bluetooth audio in high quality. An app that picks the headset microphone itself can still switch to call mode."))
                        }
                    }
                    .toggleStyle(CoralToggleStyle())
                    Rectangle().fill(t.divider).frame(height: 1)
                    HStack {
                        Text(Loc.t("Current input")).font(Fonts.font(12.5)).foregroundColor(t.secondary)
                        Spacer()
                        Text(model.input?.name ?? Loc.t("No input device")).font(Fonts.font(12.5, .medium)).lineLimit(1)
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
        VStack(alignment: .leading, spacing: 10) {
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
                    line("scroll", .green, Loc.t("Licence"), "GPL-3.0")
                    Rectangle().fill(t.divider).frame(height: 1)
                    line("antenna.radiowaves.left.and.right", .blue, Loc.t("Protocol source"), Loc.t("AirReps Studio (MIT)"))
                    Rectangle().fill(t.divider).frame(height: 1)
                    line("textformat", .violet, Loc.t("Font"), Fonts.isGeist ? "Geist (OFL 1.1)" : Loc.t("System font"))
                }
            }
            if let url = URL(string: AboutPage.repository) {
                Link(destination: url) {
                    Text(Loc.t("Source code on GitHub")).font(Fonts.font(12.5, .medium))
                        .foregroundColor(t.onCoral)
                        .padding(.horizontal, 15).padding(.vertical, 6)
                        .background(Capsule().fill(t.coralGradient))
                }
                .buttonStyle(.plain)
                .help(Loc.t("Open the project page"))
            }
        }
    }

    private func line(_ symbol: String, _ chip: Theme.Chip, _ title: String, _ value: String) -> some View {
        HStack(spacing: 10) {
            IconChip(symbol: symbol, kind: chip, size: 24)
            Text(title).font(Fonts.font(13)).foregroundColor(t.secondary)
            Spacer()
            Text(value).font(Fonts.font(13, .medium))
        }
    }
}
