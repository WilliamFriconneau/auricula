// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AuriculaCore

/// A quick level test asked for from the menu panel: the Settings window shows its sheet.
struct ThresholdTestRequest: Identifiable {
    let output: KnownOutput
    var id: DeviceKey { output.key }
}

/// The quick test: for each tone, "I hear it" or "Nothing" until the quietest level is found.
struct ThresholdSheet: View {
    @ObservedObject var model: AppModel
    let output: KnownOutput
    @Environment(\.dismiss) private var dismiss

    private enum Step { case intro, testing, failed(String), done(CalibrationOutcome) }

    @State private var step = Step.intro
    @State private var tone: ThresholdTone?
    @State private var index = 0
    @State private var search = ThresholdCalibration.Search()
    @State private var played = 0.0
    @State private var gains: [Int: Double] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Loc.t("Quick level test")).font(.headline)
            content
        }
        .padding(20)
        .frame(width: 360)
        .onDisappear { finishTone() }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .intro:
            text(Loc.t("Put this headphone on, in a quiet room. You will hear very soft beeps. This compares your headphones with each other: it is not a hearing test."))
            buttons { Button(Loc.t("Start")) { start() }.keyboardShortcut(.defaultAction) }
        case .testing:
            text(Loc.t("Tone %@ of %@", "\(index + 1)", "\(ThresholdCalibration.frequencies.count)"))
            text(Loc.t("Do you hear three beeps?"))
            buttons {
                Button(Loc.t("Play again")) { playCurrent() }
                Button(Loc.t("I hear nothing")) { answer(false) }
                Button(Loc.t("I hear them")) { answer(true) }
            }
        case .failed(let message):
            text(message)
            buttons { Button(Loc.t("Start")) { start() }.keyboardShortcut(.defaultAction) }
        case .done(.reference):
            text(Loc.t("Saved. This headphone is now the reference for the others."))
            buttons { EmptyView() }
        case .done(.applied(let value)):
            text(Loc.t("Saved: %@ at full volume, compared with the reference. Estimate.", Loc.decibels(value)))
            buttons { EmptyView() }
        case .done(.needsConfirmation(let value)):
            text(Loc.t("The test suggests %@ at full volume. This would limit this headphone less than today.", Loc.decibels(value)))
            buttons { Button(Loc.t("Use this value")) { model.setCalibration(output.key, value); dismiss() } }
        case .done(.unusable):
            text(Loc.t("The answers do not agree enough. Try again in a quieter place."))
            buttons { Button(Loc.t("Start")) { start() } }
        }
    }

    private func text(_ value: String) -> some View {
        Text(value).fixedSize(horizontal: false, vertical: true)
    }

    private func buttons<B: View>(@ViewBuilder _ extra: () -> B) -> some View {
        HStack {
            Button(Loc.t("Close")) { dismiss() }.keyboardShortcut(.cancelAction)
            Spacer()
            extra()
        }
    }

    private func start() {
        guard let device = model.currentDevice(for: output.key) else {
            step = .failed(Loc.t("Choose this headphone as the sound output first."))
            return
        }
        guard let tone = ThresholdTone(device: device) else {
            step = .failed(Loc.t("This output does not give its level in dB: the test cannot be done."))
            return
        }
        self.tone = tone
        index = 0
        gains = [:]
        search = ThresholdCalibration.Search()
        step = .testing
        playCurrent()
    }

    private func playCurrent() {
        guard case .play(let gain) = search.state else { return }
        guard let real = tone?.play(frequency: ThresholdCalibration.frequencies[index], gain: gain) else {
            finishTone()
            step = .failed(Loc.t("The sound output changed: the test was stopped."))
            return
        }
        played = real
    }

    private func answer(_ heard: Bool) {
        search.answer(heard: heard)
        switch search.state {
        case .play:
            playCurrent()
        case .found:
            // The gain really played: device volumes move in steps.
            gains[ThresholdCalibration.frequencies[index]] = played
            next()
        case .notHeard, .tooQuietToFind:
            // The frequencies that only get kept may be missing; the others stop the test.
            guard !ThresholdCalibration.comparisonFrequencies.contains(ThresholdCalibration.frequencies[index]) else {
                finishTone()
                step = .done(.unusable)
                return
            }
            next()
        }
    }

    private func next() {
        index += 1
        if index < ThresholdCalibration.frequencies.count {
            search = ThresholdCalibration.Search()
            playCurrent()
        } else {
            finishTone()
            step = .done(model.recordThresholds(output.key, gains))
        }
    }

    private func finishTone() {
        tone?.stop()
        tone = nil
    }
}
