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

    public static let width: CGFloat = 320

    public var body: some View {
        VStack(alignment: .leading, spacing: Layout.cardSpacing) {
            header
            outputCard
            micCard
            footer
        }
        .padding(12)
        .frame(width: QuickSettingsView.width)
        .themed()
    }

    // MARK: Header

    private var header: some View {
        let name = model.output?.name ?? Loc.t("No output device")
        return HStack(spacing: Layout.chipGap) {
            IconChip(symbol: model.activeSymbol, kind: model.activeChipKind, size: Layout.headerChip)
            VStack(alignment: .leading, spacing: 1) {
                NameText(name: name, size: 14, weight: .semibold)
                    .lineLimit(1).truncationMode(.middle)
                    .help(name)
                Text(Loc.t("Current output")).font(Fonts.font(11.5)).foregroundColor(t.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Layout.cardPadding)
    }

    // MARK: Limiter / no limit / question

    @ViewBuilder private var outputCard: some View {
        switch model.activeState {
        case .limited(let known):
            Card { limiterContent(known) }
        case .question(let known):
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    noLimitLine
                    Divider1()
                    question(known)
                }
            }
        case .noLimit:
            Card { noLimitLine }
        case .noOutput:
            Card {
                Text(Loc.t("No output device")).font(Fonts.font(13)).foregroundColor(t.secondary)
            }
        }
    }

    /// One line with a small icon: the lock for outputs that are never limited (speakers, screens),
    /// a plain statement for an output that is simply not ticked.
    private var noLimitLine: some View {
        let never = model.activeKnown.map { !$0.canBeHeadphone } ?? false
        return HStack(spacing: 8) {
            Image(systemName: never ? "lock.fill" : "speaker.wave.2")
                .font(.system(size: 12, weight: .semibold)).foregroundColor(t.secondary)
                .frame(width: 16)
            Text(never ? Loc.t("Speakers: never limited") : Loc.t("No limit on this output"))
                .font(Fonts.font(13)).lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength: 0)
        }
    }

    private func limiterContent(_ known: KnownOutput) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { known.limiterEnabled }, set: { model.setLimiter(known.key, $0) })) {
                RowTitle(symbol: "ear", kind: .green, title: Loc.t("Limiter"), size: Layout.headerChip)
            }
            .toggleStyle(CoralToggleStyle())
            HStack(spacing: 10) {
                CoralSlider(value: Binding(get: { known.targetDB }, set: { model.setTarget(known.key, $0) }),
                            range: AudioSettings.targetRange)
                    .disabled(!known.limiterEnabled)
                Text(Loc.t("%@ dB", String(Int(known.targetDB.rounded()))))
                    .font(Fonts.font(12, .medium)).monospacedDigit().lineLimit(1).fixedSize()
                RiskBadge(targetDB: known.targetDB).opacity(known.limiterEnabled ? 1 : 0.4)
            }
        }
    }

    private func question(_ known: KnownOutput) -> some View {
        HStack(spacing: 8) {
            Text(Loc.t("Is this a headphone?")).font(Fonts.font(13)).lineLimit(1)
            Spacer(minLength: 4)
            Button(Loc.t("Yes")) { model.answer(known.key, isHeadphone: true) }
                .buttonStyle(PillButtonStyle(primary: true, small: true))
            Button(Loc.t("No")) { model.answer(known.key, isHeadphone: false) }
                .buttonStyle(PillButtonStyle(primary: false, small: true))
        }
    }

    // MARK: Microphone

    private var micCard: some View {
        Card {
            Toggle(isOn: model.binding(\.blockHeadsetMic)) {
                RowTitle(symbol: "mic.slash", kind: .violet, title: Loc.t("Block headset microphone"),
                         size: Layout.headerChip, weight: .medium, shrinks: true,
                         subtitle: model.headsetMicPresent ? nil : Loc.t("No headset connected"))
            }
            .toggleStyle(CoralToggleStyle())
            .disabled(!model.headsetMicPresent)
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 0) {
            footerRow(Loc.t("Settings…"), shortcut: "⌘,") { openSettings() }
                .keyboardShortcut(",", modifiers: .command)
            footerRow(Loc.t("Quit"), shortcut: "⌘Q") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q", modifiers: .command)
        }
    }

    private func footerRow(_ title: String, shortcut: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(Fonts.font(13)).foregroundColor(t.text)
                Spacer()
                Text(verbatim: shortcut).font(Fonts.font(12)).foregroundColor(t.secondary)
            }
            .padding(.horizontal, Layout.cardPadding)
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
