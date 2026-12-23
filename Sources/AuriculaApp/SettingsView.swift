// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
import AuriculaCore

/// The panes of the Settings window, in toolbar order.
public enum SettingsTab: String, CaseIterable, Identifiable {
    case casques, limiteur, micro, ecouteurs
    public var id: String { rawValue }

    var title: String {
        switch self {
        case .casques: return Loc.t("Outputs")
        case .limiteur: return Loc.t("Limiter")
        case .micro: return Loc.t("Microphone")
        case .ecouteurs: return Loc.t("Earbuds")
        }
    }

    var symbol: String {
        let s: String
        switch self {
        case .casques: s = "hifispeaker"
        case .limiteur: s = "ear"
        case .micro: s = "mic"
        case .ecouteurs: s = "airpods"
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
    }
}

/// One pane: a grouped form, as in System Settings.
struct SettingsPane: View {
    let tab: SettingsTab
    let model: AppModel
    /// Height of the two scrolling panes; the renders pass a taller one to show them whole.
    var height: CGFloat = 480

    private static let width: CGFloat = 540

    var body: some View {
        switch tab {
        // These two grow with the outputs and the earbuds: fixed height, the form scrolls.
        case .casques: HeadphonesPage(model: model).formStyle(.grouped).frame(width: Self.width, height: height)
        case .ecouteurs: EarbudsPage(controller: model.headphones).formStyle(.grouped).frame(width: Self.width, height: height)
        case .limiteur: LimiterPage(model: model).formStyle(.grouped).frame(width: Self.width).fixedSize(horizontal: false, vertical: true)
        case .micro: MicPage(model: model).formStyle(.grouped).frame(width: Self.width).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A level in dB: name and risk on the left, slider and value on the right.
private struct LevelRow: View {
    let title: String
    @Binding var value: Double

    var body: some View {
        let risk = LimiterDisplay.riskCategory(targetDB: value.rounded())
        LabeledContent {
            HStack {
                // Whole decibels, without the tick marks a stepped slider would draw for each one.
                Slider(value: Binding(get: { value }, set: { value = $0.rounded() }), in: AudioSettings.targetRange) {
                    Text(title)
                }
                .labelsHidden()
                .frame(width: 200)
                .accessibilityValue("\(Loc.decibels(value)), \(risk.title)")
                Text(Loc.decibels(value)).monospacedDigit().frame(minWidth: 48, alignment: .trailing)
            }
        } label: {
            Text(title)
            RiskLabel(risk: risk, text: risk.title)
            Text(Loc.t("Estimate, not a measurement: it does not guarantee your hearing is protected."))
        }
    }
}

private struct RiskLabel: View {
    let risk: RiskCategory
    let text: String

    var body: some View {
        Label { Text(text) } icon: { Image(systemName: risk.symbol).foregroundStyle(risk.color) }
    }
}

// MARK: - Outputs

private struct HeadphonesPage: View {
    @ObservedObject var model: AppModel
    @State private var forgetting: KnownOutput?

    private var sorted: [KnownOutput] {
        model.store.outputs.sorted {
            let a = $0.key == model.outputKey, b = $1.key == model.outputKey
            if a != b { return a }
            return $0.lastSeen > $1.lastSeen
        }
    }

    var body: some View {
        let outputs = sorted
        Form {
            if outputs.isEmpty {
                Text(Loc.t("No output seen yet")).foregroundStyle(.secondary)
            }
            ForEach(outputs) { out in
                Section {
                    rows(out)
                } header: {
                    HStack {
                        Label(out.displayName, systemImage: out.symbol)
                        Spacer()
                        if out.key == model.outputKey {
                            Text(Loc.t("Current output")).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    if out.key == outputs.last?.key {
                        Text(Loc.t("The headphone limiter only acts on outputs you mark as headphones.") + " "
                            + Loc.t("Speakers can have a volume maximum, off by default."))
                    }
                }
            }
            Section {
                Toggle(Loc.t("Scroll on the menu bar icon to change the volume"), isOn: model.binding(\.scrollOnIcon))
            }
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

    @ViewBuilder private func speakerRows(_ out: KnownOutput) -> some View {
        if model.volumeIsSettable(out.key) {
            Toggle(isOn: Binding(get: { out.speakerLimitOn == true },
                                 set: { model.setSpeakerLimit(out.key, $0) })) {
                Text(Loc.t("Limit volume"))
                Text(model.limiterWarning(for: out.key)
                     ?? Loc.t("Keeps the volume at or below this level while Auricula is running."))
            }
            if out.speakerLimitOn == true {
                Stepper(Loc.t("Maximum volume: %@", Loc.percent(out.speakerPercent)),
                        value: Binding(get: { out.speakerPercent }, set: { model.setSpeakerPercent(out.key, $0) }),
                        in: KnownOutput.speakerPercentRange, step: 5)
            }
        } else {
            LabeledContent(Loc.t("Limiter"), value: Loc.t("Volume not adjustable"))
        }
    }

    @ViewBuilder private func rows(_ out: KnownOutput) -> some View {
        LabeledContent(Loc.t("Type"), value: out.typeName)
        if out.canBeHeadphone {
            Toggle(Loc.t("This is a headphone"),
                   isOn: Binding(get: { out.isHeadphone }, set: { model.setHeadphone(out.key, $0) }))
            if out.isHeadphone {
                Toggle(isOn: Binding(get: { out.limiterEnabled }, set: { model.setLimiter(out.key, $0) })) {
                    Text(Loc.t("Limiter"))
                    Text(model.limiterWarning(for: out.key)
                         ?? Loc.t("Turns the headphone down to aim for the chosen level."))
                }
                LevelRow(title: Loc.t("Maximum level"),
                         value: Binding(get: { out.targetDB }, set: { model.setTarget(out.key, $0) }))
                    .disabled(!out.limiterEnabled)
            }
        }
        if out.kind == .display {
            LabeledContent(Loc.t("Limiter"), value: Loc.t("Not available for a screen"))
        } else if out.canTakeSpeakerLimit {
            speakerRows(out)
        }
        // Not for the current output, nor for the ones that are always there.
        if model.canForget(out.key) {
            HStack {
                Spacer()
                Button(Loc.t("Forget This Output…")) { forgetting = out }
            }
        }
    }
}

// MARK: - Limiter

private struct LimiterPage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section {
                Picker(Loc.t("Limiter mode"), selection: model.binding(\.useVolumeCap)) {
                    Text(Loc.t("Simple")).tag(true)
                    Text(Loc.t("Precise")).tag(false)
                }
                .pickerStyle(.radioGroup)
                if !LimiterController.signalLimiterAvailable {
                    Label(Loc.t("Precise mode needs macOS 14.2 or later."), systemImage: "exclamationmark.triangle")
                }
            } footer: {
                Text(Loc.t("Simple blocks the volume slider and needs no permission; a very loud app can still sound loud. Precise lowers the sound itself and asks for audio access."))
            }
            Section {
                LabeledContent(Loc.t("Real volume at 100%")) {
                    HStack {
                        Text(Loc.decibels(model.store.global.calibratedMaxDB)).monospacedDigit()
                        Stepper(Loc.t("Real volume at 100%"), value: model.binding(\.calibratedMaxDB),
                                in: AudioSettings.calibrationRange, step: 1)
                            .labelsHidden()
                            .accessibilityValue(Loc.decibels(model.store.global.calibratedMaxDB))
                    }
                }
            } footer: {
                Text(Loc.t("The level your headphones reach at full volume. Leave 100 dB if you do not know."))
            }
            Section {
                LevelRow(title: Loc.t("Limit for a new headphone"), value: model.binding(\.defaultTargetDB))
            } footer: {
                Text(Loc.t("Proposed when you mark an output as a headphone. Each headphone then keeps its own limit."))
            }
            Section {
                RiskLabel(risk: .safe, text: Loc.t("Moderate ≤ 80 dB"))
                RiskLabel(risk: .loud, text: Loc.t("High 81–90 dB"))
                RiskLabel(risk: .risky, text: Loc.t("Dangerous > 90 dB"))
            } header: {
                Text(Loc.t("Levels"))
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Loc.t("WHO safe listening time per week: 80 dB, 40 h; 85 dB, 12 h 30; 90 dB, 4 h; 95 dB, 1 h 15; 100 dB, 20 min. The colors are Auricula's choice, not a WHO rule. The dB shown are estimated from the calibration."))
                    Link(Loc.t("Source: World Health Organization, 6 March 2026"),
                         destination: URL(string: "https://www.who.int/news-room/questions-and-answers/item/deafness-and-hearing-loss-safe-listening")!)
                }
            }
        }
    }
}

// MARK: - Microphone

private struct MicPage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section {
                Toggle(isOn: model.binding(\.blockHeadsetMic)) {
                    Text(Loc.t("Block headset microphone"))
                    if !model.headsetMicPresent { Text(Loc.t("No headset connected")) }
                }
                .disabled(!model.headsetMicPresent)
                LabeledContent(Loc.t("Current input"), value: model.input?.name ?? Loc.t("No input device"))
                if let message = model.micMessage { Text(message).foregroundStyle(.secondary) }
            } footer: {
                Text(Loc.t("Keeps Bluetooth audio in high quality. An app that picks the headset microphone itself can still switch to call mode."))
            }
        }
    }
}
