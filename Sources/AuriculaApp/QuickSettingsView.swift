// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
import AuriculaCore

/// The quick settings in the menu bar (Control Center style): active output, limiter, microphone,
/// and a link to the Settings window. Everything else lives in `SettingsView`.
public struct QuickSettingsView: View {
    @ObservedObject var model: AppModel
    @Environment(\.colorScheme) private var scheme

    public init(model: AppModel) { self.model = model }

    private var t: Theme { Theme(scheme) }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            outputCard
            micCard
            footer
        }
        .padding(14)
        .frame(width: 300)
        .themed()
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            IconChip(symbol: model.activeSymbol, kind: .coral, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.output?.name ?? Loc.t("No output device"))
                    .font(Fonts.font(14, .semibold)).lineLimit(1).truncationMode(.tail)
                Text(Loc.t("Active output")).font(Fonts.font(11.5)).foregroundColor(t.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
    }

    // MARK: Limiter / no limit / question

    @ViewBuilder private var outputCard: some View {
        switch model.activeState {
        case .designated(let known):
            Card(padding: 12) { limiterContent(known) }
        case .question(let known):
            Card(padding: 12) { question(known) }
        case .notDesignated:
            Card(padding: 12) {
                HStack(spacing: 10) {
                    IconChip(symbol: "shield.slash", kind: .gray, size: 26)
                    Text(Loc.t("%@: no limit", model.output?.name ?? "")).font(Fonts.font(13))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
        case .none:
            Card(padding: 12) {
                HStack(spacing: 10) {
                    IconChip(symbol: "shield.slash", kind: .gray, size: 26)
                    Text(Loc.t("No output device")).font(Fonts.font(13)).foregroundColor(t.secondary)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func limiterContent(_ known: KnownOutput) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { known.limiterEnabled }, set: { model.setLimiter(known.key, $0) })) {
                HStack(spacing: 10) {
                    IconChip(symbol: "ear", kind: .green, size: 26)
                    Text(Loc.t("Limiter")).font(Fonts.font(13, .medium))
                }
            }
            .toggleStyle(CoralToggleStyle())
            HStack(spacing: 10) {
                CoralSlider(value: Binding(get: { known.targetDB }, set: { model.setTarget(known.key, $0) }),
                            range: AudioSettings.targetRange)
                    .disabled(!known.limiterEnabled)
                Text(Loc.t("%@ dB", String(Int(known.targetDB.rounded()))))
                    .font(Fonts.font(12, .medium)).monospacedDigit().frame(width: 44, alignment: .trailing)
                RiskBadge(targetDB: known.targetDB).opacity(known.limiterEnabled ? 1 : 0.4)
            }
        }
    }

    private func question(_ known: KnownOutput) -> some View {
        HStack(spacing: 8) {
            IconChip(symbol: "questionmark", kind: .amber, size: 26)
            Text(Loc.t("New output: is it a headphone?")).font(Fonts.font(12.5))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(Loc.t("Yes")) { model.answer(known.key, isHeadphone: true) }
                .buttonStyle(PillButtonStyle(primary: true, small: true))
            Button(Loc.t("No")) { model.answer(known.key, isHeadphone: false) }
                .buttonStyle(PillButtonStyle(primary: false, small: true))
        }
    }

    // MARK: Microphone

    private var micCard: some View {
        Card(padding: 12) {
            Toggle(isOn: model.binding(\.blockHeadsetMic)) {
                HStack(spacing: 10) {
                    IconChip(symbol: "mic.slash", kind: .violet, size: 26)
                    Text(Loc.t("Headset microphone blocked")).font(Fonts.font(13, .medium))
                        .lineLimit(1).minimumScaleFactor(0.9)
                }
            }
            .toggleStyle(CoralToggleStyle())
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Button(Loc.t("Settings…")) { openSettings() }
                .buttonStyle(.plain)
                .font(Fonts.font(12.5, .medium))
                .foregroundColor(t.coralText)
                .keyboardShortcut(",", modifiers: .command)
            Spacer()
            Button(Loc.t("Quit")) { NSApplication.shared.terminate(nil) }
                .buttonStyle(.plain)
                .font(Fonts.font(12))
                .foregroundColor(t.secondary)
        }
        .padding(.horizontal, 4)
    }

    private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if #available(macOS 14.0, *) {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        } else {
            NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
        }
    }
}
