// SPDX-License-Identifier: GPL-3.0-or-later
import Charts
import SwiftUI
import AuriculaCore

/// The equalizer of one output, in its settings: off by default, five fixed bands.
struct EqualizerSettings: View {
    @ObservedObject var model: AppModel
    let output: KnownOutput
    @Environment(\.colorScheme) private var colorScheme
    /// What the earbuds' own equalizer does to the sound: only `modifiesSound` adds to this one.
    let earbudsEqualizerEffect: EqualizerStacking.Effect
    /// True when that equalizer comes from the phone app, which the note names instead.
    let earbudsEqualizerFromPhoneApp: Bool

    private static let labels = ["100 Hz", "300 Hz", "1 kHz", "3 kHz", "8 kHz"]
    private static var bands: [(frequency: Double, label: String)] {
        zip(EqualizerCurve.comfortBands, labels).map { ($0.0.frequency, $0.1) }
    }

    @State var undo: EqualizerUndo?

    private var gains: [Double] {
        Self.bands.map { band in
            output.equalizer?.bands.first { $0.frequency == band.frequency }?.gainDB ?? 0
        }
    }

    private var on: Bool { output.equalizerOn == true }

    /// Where the maximum is a volume position, a boost would pass it: only cuts are applied.
    private var cutsOnly: Bool { model.store.plan(for: output.key)?.useVolumeCap == true }

    /// Grey of the chart axis labels and the five gain values: the secondary grey of the light
    /// appearance read 3,90:1 on the card, under the 4,5:1 that text this size needs. #707070 holds
    /// 4,62:1 on the light card; #9D9D9D holds 5,65:1 on the dark one.
    private var axisText: Color {
        colorScheme == .dark
            ? Color(red: 0x9D / 255, green: 0x9D / 255, blue: 0x9D / 255)
            : Color(red: 0x70 / 255, green: 0x70 / 255, blue: 0x70 / 255)
    }

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { on }, set: { model.setEqualizerOn(output.key, $0) })) {
                Text(Loc.t("Equalizer"))
                Text(Loc.t("A comfort setting, not a hearing correction."))
                    .font(.footnote).foregroundStyle(Color.primary)
            }
            .disabled(!LimiterController.signalLimiterAvailable)
            .accessibilityIdentifier("auricula.output.equalizer")
            if on { earbudsEqualizerNotice }
            if output.isHeadphone && output.canBeHeadphone && LimiterController.signalLimiterAvailable {
                suggestionRow
            }
            if on && LimiterController.signalLimiterAvailable {
                chart
                ForEach(Self.bands.indices, id: \.self) { slider($0) }
                HStack {
                    Spacer(minLength: 0)
                    Button(Loc.t("Reset to Flat")) { model.setEqualizer(output.key, .comfort(gains: [0, 0, 0, 0, 0])) }
                        .disabled(gains.allSatisfy { $0 == 0 })
                }
            }
        } footer: {
            if let note {
                Text(note).font(.footnote).foregroundStyle(Color.primary)
            }
        }
    }

    /// One phrase at most: the earbuds' equalizer shapes the sound only when its effect says so.
    /// A setting from the phone app keeps its own sentence; any other active preset gets the short one.
    @ViewBuilder private var earbudsEqualizerNotice: some View {
        if earbudsEqualizerEffect == .modifiesSound {
            if earbudsEqualizerFromPhoneApp {
                Text(Loc.t("This equalizer comes from the Nothing app (Personal Sound, or a profile). Keep a single equalizer: two add up."))
                    .font(.footnote).foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("auricula.earbuds.equalizerWarning")
            } else {
                Text(Loc.t("Both equalizers add up."))
                    .font(.footnote).foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var note: String? {
        if !LimiterController.signalLimiterAvailable { return Loc.t("The equalizer needs macOS 14.2 or later.") }
        guard on else { return nil }
        if output.key == model.outputKey && model.equalizerFailed {
            return Loc.t("The equalizer is not applied. Is system audio recording allowed?")
        }
        if cutsOnly { return Loc.t("This output has a maximum volume: only cuts are applied, no boosts.") }
        return nil
    }

    /// Never applied on its own: one button to apply, the same place to undo.
    private var suggestionRow: some View {
        let suggestion = model.store.equalizerSuggestion(for: output.key)
        return LabeledContent {
            if let undo, undo.key == output.key {
                Button(Loc.t("Undo Suggestion")) {
                    model.undoEqualizer(undo)
                    self.undo = nil
                }
            } else {
                Button(Loc.t("Suggest a Curve")) { undo = model.applyEqualizerSuggestion(output.key) }
                    .disabled(!canApply(suggestion))
                    .accessibilityIdentifier("auricula.output.equalizer.suggest")
            }
        } label: {
            Text(Loc.t("From the level test"))
            Text(explanation(suggestion)).foregroundStyle(Color.primary)
        }
    }

    private func canApply(_ suggestion: EqualizerSuggestion) -> Bool {
        if case .curve = suggestion { return true }
        return false
    }

    private func explanation(_ suggestion: EqualizerSuggestion) -> String {
        switch suggestion {
        case .noTest: return Loc.t("No suggestion: run the quick level test on this headphone first.")
        case .incompleteTest: return Loc.t("No suggestion: the last level test is incomplete.")
        case .noChange: return Loc.t("No suggestion: the last level test calls for no change.")
        case .curve:
            // Keep the number and its unit together, and "au plus" in French: a line may not break them.
            return Loc.t("A starting point to adjust by ear, at most 6 dB per band.")
                .replacingOccurrences(of: "6 dB", with: "6\u{00A0}dB")
                .replacingOccurrences(of: "au plus", with: "au\u{00A0}plus")
        }
    }

    private var chart: some View {
        Chart(Array(zip(Self.bands, gains)), id: \.0.frequency) { band, gain in
            LineMark(x: .value(Loc.t("Frequency"), band.label), y: .value(Loc.t("Gain"), gain))
                .foregroundStyle(AuriculaAccent.switchOn)
            PointMark(x: .value(Loc.t("Frequency"), band.label), y: .value(Loc.t("Gain"), gain))
                .foregroundStyle(AuriculaAccent.switchOn)
        }
        .chartYScale(domain: EqualizerBand.gainRange)
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let label = value.as(String.self) {
                        Text(label).foregroundStyle(axisText)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: [-10, -5, 0, 5, 10]) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let tick = value.as(Double.self) {
                        Text(EqualizerGainText.axisTick(tick)).foregroundStyle(axisText)
                    }
                }
            }
        }
        .frame(height: 90)
        .accessibilityHidden(true)
    }

    private func slider(_ index: Int) -> some View {
        let label = Self.bands[index].label
        let value = gains[index]
        let shown = EqualizerGainText.gain(value)
        return HStack(spacing: 10) {
            Text(label).frame(width: 50, alignment: .leading)
            Slider(value: Binding(get: { value }, set: { new in
                var all = gains
                all[index] = new.rounded()
                model.setEqualizer(output.key, .comfort(gains: all))
            }), in: EqualizerBand.gainRange) { Text(label) }
                .labelsHidden()
                .accessibilityValue(shown)
            Text(shown).monospacedDigit().foregroundStyle(axisText).frame(width: 56, alignment: .trailing)
        }
    }
}
