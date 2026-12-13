// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
import AuriculaCore

/// The short menu-bar view: status, limiter on/off, maximum volume, and a
/// button that opens the Settings window. All the detailed settings live in
/// `SettingsView`.
public struct MenuView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var headphones: HeadphoneController

    public init(model: AppModel) {
        self.model = model
        headphones = model.headphones
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            limiterRow
            maxVolume
            HStack {
                Button(Loc.t("Settings…")) { openSettings() }
                Spacer()
                Button(Loc.t("Quit")) { NSApplication.shared.terminate(nil) }
            }
            .controlSize(.small)
            Text(verbatim: "Auricula \(AuriculaInfo.version) · GPL-3.0").font(.caption2).foregroundColor(.secondary)
        }
        .padding(12)
        .frame(width: 320)
    }

    // MARK: - Status

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: "headphones")
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Auricula").font(.headline)
                if let out = model.output {
                    Text(Loc.t("Output: %@", out.name)).font(.caption).foregroundColor(.secondary).lineLimit(1)
                    if !model.outputIsHeadphone {
                        Text(Loc.t("No headphone connected: no limit")).font(.caption).foregroundColor(.orange)
                    }
                } else {
                    Text(Loc.t("No output device")).font(.caption).foregroundColor(.secondary)
                }
            }
            Spacer()
        }
    }

    // MARK: - Limiter on/off

    private var limiterRow: some View {
        Toggle(Loc.t("Limit output level"), isOn: model.binding(\.limiterEnabled, \.limiterEnabled))
            .disabled(model.output == nil)
    }

    // MARK: - Maximum volume (volet C)

    private var maxVolume: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(Loc.t("Headphone maximum volume")).font(.callout)
                    Spacer()
                    riskBadge
                }
                Slider(value: model.binding(\.targetDB, \.targetDB), in: AudioSettings.targetRange, step: 1)
                    .disabled(model.output == nil)
                HStack {
                    Text(volumeLabel).font(.caption).monospacedDigit()
                    Spacer()
                    if let level = model.estimatedLevel {
                        Text(Loc.t("≈ %@ dB (estimate)", String(Int(level.rounded())))).font(.caption).monospacedDigit()
                    }
                }
            }
        }
    }

    /// "60 % of volume (85 dB)" — the limit expressed as a percentage of the
    /// volume slider, with the dB in parentheses.
    private var volumeLabel: String {
        let target = model.effective.targetDB
        let cal = model.effective.calibratedMaxDB
        let pct = LimiterDisplay.volumePercent(targetDB: target, calibratedMaxDB: cal)
        return Loc.t("%@ %% of volume (%@ dB)", String(Int(pct.rounded())), String(Int(target.rounded())))
    }

    private var riskBadge: some View {
        let cat = LimiterDisplay.riskCategory(targetDB: model.effective.targetDB)
        return Text(riskLabel(cat))
            .font(.caption.bold())
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(riskColor(cat).opacity(0.15))
            .foregroundColor(riskColor(cat))
            .clipShape(Capsule())
    }

    private func riskLabel(_ cat: RiskCategory) -> String {
        switch cat {
        case .safe: return Loc.t("Safe")
        case .loud: return Loc.t("Loud")
        case .risky: return Loc.t("Risky")
        }
    }

    private func riskColor(_ cat: RiskCategory) -> Color {
        switch cat {
        case .safe: return .green
        case .loud: return .orange
        case .risky: return .red
        }
    }

    // MARK: - Open Settings

    private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if #available(macOS 14.0, *) {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        } else {
            NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
        }
    }
}
