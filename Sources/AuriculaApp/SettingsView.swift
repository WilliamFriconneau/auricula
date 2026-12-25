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

/// The Settings window (⌘,): the system toolbar of panes, which also names the window, and
/// reopens on the last pane used.
public struct SettingsView: View {
    let model: AppModel
    @AppStorage("settings.pane") private var pane: SettingsTab = .casques

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        TabView(selection: $pane) {
            ForEach(SettingsTab.allCases) { tab in
                SettingsPane(tab: tab, model: model)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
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

/// One pane: a grouped form, as in System Settings.
struct SettingsPane: View {
    let tab: SettingsTab
    let model: AppModel
    /// Height of the scrolling pane; the renders pass a taller one to show them whole.
    var height: CGFloat = 520

    private static let width: CGFloat = 540

    var body: some View {
        switch tab {
        // Grows with the outputs and the earbuds: fixed height, the tiles and the inspector scroll.
        case .casques: OutputsPage(model: model).formStyle(.grouped).frame(width: OutputsPage.width, height: height)
        case .limiteur: LimiterPage(model: model).formStyle(.grouped).frame(width: Self.width).fixedSize(horizontal: false, vertical: true)
        case .general: GeneralPage(model: model).formStyle(.grouped).frame(width: Self.width).fixedSize(horizontal: false, vertical: true)
        case .permissions: PermissionsPage(model: model).formStyle(.grouped).frame(width: Self.width).fixedSize(horizontal: false, vertical: true)
        }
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

/// The risk zones of the limit scale, in proportion to the slider below them.
private struct RiskScale: View {
    var body: some View {
        let range = AudioSettings.targetRange
        let span = range.upperBound - range.lowerBound
        GeometryReader { geometry in
            HStack(spacing: 2) {
                RiskCategory.safe.color.frame(width: geometry.size.width * (80 - range.lowerBound) / span)
                RiskCategory.loud.color.frame(width: geometry.size.width * 10 / span)
                RiskCategory.risky.color
            }
        }
        .frame(height: 8)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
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
                Image(systemName: symbol).font(.title).foregroundStyle(selected ? Color.accentColor : Color.secondary)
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
            .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: selected ? 2 : 1))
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
                        Button { showsLevels = true } label: { Image(systemName: "questionmark.circle") }
                            .buttonStyle(.borderless)
                            .help(Loc.t("Levels"))
                            .accessibilityLabel(Loc.t("Levels"))
                            .popover(isPresented: $showsLevels) { levels }
                    }
                    Text(Loc.decibels(value)).font(.title.bold()).monospacedDigit()
                    RiskScale()
                    Slider(value: Binding(get: { value }, set: { model.sharedTarget.wrappedValue = $0.rounded() }),
                           in: AudioSettings.targetRange) { Text(Loc.t("Shared limit")) }
                        .labelsHidden()
                        .accessibilityValue("\(Loc.decibels(value)), \(risk.title)")
                    RiskLabel(risk: risk, text: risk.title)
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        LabeledContent(Loc.t("Level now (estimate)")) { Text(model.liveLevelDB().map { Loc.decibels($0.rounded()) } ?? "–").foregroundStyle(Color.primary) }
                            .monospacedDigit()
                    }
                    if model.liveLevelDB() == nil {
                        Text(Loc.t("Shown while the Precise limiter is working and sound is playing."))
                            .font(.footnote).foregroundStyle(Color.primary)
                    }
                    Text(Loc.t("Used by every headphone that has no limit of its own."))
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
                Text(Loc.t("Simple blocks the volume slider and needs no permission; a very loud app can still sound loud. Precise lowers the sound itself and asks for audio access.")).foregroundStyle(Color.primary)
            }
        }
    }

    private var levels: some View {
        VStack(alignment: .leading, spacing: 6) {
            RiskLabel(risk: .safe, text: Loc.t("Moderate ≤ 80 dB"))
            RiskLabel(risk: .loud, text: Loc.t("High 81–90 dB"))
            RiskLabel(risk: .risky, text: Loc.t("Dangerous > 90 dB"))
            Text(Loc.t("WHO safe listening time per week: 80 dB, 40 h; 85 dB, 12 h 30; 90 dB, 4 h; 95 dB, 1 h 15; 100 dB, 20 min. The colors are Auricula's choice, not a WHO rule. The dB shown are estimated from the calibration.")).foregroundStyle(Color.primary)
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
            Link(Loc.t("Source: World Health Organization, 6 March 2026"),
                 destination: URL(string: "https://www.who.int/news-room/questions-and-answers/item/deafness-and-hearing-loss-safe-listening")!)
        }
        .padding(16)
        .frame(width: 320)
    }
}

// MARK: - General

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
