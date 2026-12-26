// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit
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
    /// Renders only: starts on a beep, with no tone and no sound device touched.
    var previewBeep: Int? = nil
    @Environment(\.dismiss) private var dismiss

    private enum Step { case intro, testing, failed(String), done(CalibrationOutcome) }

    @State private var step = Step.intro
    @State private var tone: ThresholdTone?
    @State private var index = 0
    @State private var search = ThresholdCalibration.Search()
    @State private var played = 0.0
    @State private var gains: [Int: Double] = [:]
    /// The test waits while someone else's sound plays, instead of playing over it.
    @State private var gate = TestToneGate()
    @State private var waitingForQuiet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Loc.t("Set up your headphones")).font(.headline)
            content
        }
        .padding(20)
        .frame(width: 360)
        .onAppear {
            if let previewBeep, case .intro = step {
                index = min(previewBeep, ThresholdCalibration.frequencies.count - 1)
                step = .testing
            }
        }
        .onDisappear { finishTone() }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .intro:
            text(Loc.t("You will hear very soft beeps."))
            text(Loc.t("It is not about hearing well, only about hearing them or not."))
            text(Loc.t("This is not a hearing test."))
            text(Loc.t("During the test, Auricula sets the volume to a safe level."))
            text(Loc.t("If another sound plays, the test waits."))
            buttons { Button(Loc.t("Start")) { start() }.keyboardShortcut(.defaultAction) }
        case .testing:
            text(beepLine)
            if waitingForQuiet {
                text(Loc.t("Waiting for the other sound to stop."))
            }
            // The two answers keep a line of their own, stacked in every language, so they never
            // squeeze each other nor the two actions below. Same tinted capsule for both, so
            // neither looks disabled.
            VStack(alignment: .leading, spacing: 6) {
                Button(Loc.t("I hear them")) { answer(true) }
                    .buttonStyle(TintedCapsuleButtonStyle())
                    .accessibilityIdentifier("auricula.threshold.heard")
                Button(Loc.t("I hear nothing")) { answer(false) }
                    .buttonStyle(TintedCapsuleButtonStyle())
                    .accessibilityIdentifier("auricula.threshold.nothing")
            }
            buttons { Button(Loc.t("Play again")) { playCurrent() } }
        case .failed(let message):
            text(message)
            buttons { Button(Loc.t("Start")) { start() }.keyboardShortcut(.defaultAction) }
        case .done(.reference):
            text(Loc.t("Saved. This headphone is now the reference for the others."))
            buttons(cancels: false) { EmptyView() }
        case .done(.applied(let value)):
            text(Loc.t("Saved: %@ at full volume, compared with the reference. Estimate.", Loc.decibels(value)))
            buttons(cancels: false) { EmptyView() }
        case .done(.needsConfirmation(let value)):
            text(Loc.t("The test suggests %@ at full volume. This would limit this headphone less than today.", Loc.decibels(value)))
            buttons(cancels: false) { Button(Loc.t("Use this value")) { model.setCalibration(output.key, value); dismiss() } }
        case .done(.unusable):
            text(Loc.t("The answers do not agree enough. Try again in a quieter place."))
            buttons { Button(Loc.t("Start")) { start() } }
        }
    }

    /// "BIP 3 SUR 6 · 1 000 Hz": which beep of how many, and its frequency. The thousands
    /// separator follows the language: a no-break space in French, a comma in English.
    private var beepLine: String {
        let separator = Loc.language == "fr" ? "\u{00A0}" : ","
        return Loc.t("Beep %@ of %@ · %@ Hz", "\(index + 1)", "\(ThresholdCalibration.frequencies.count)",
                     ThresholdCalibration.frequencyLabel(ThresholdCalibration.frequencies[index],
                                                         thousandsSeparator: separator))
    }

    private func text(_ value: String) -> some View {
        Text(value).fixedSize(horizontal: false, vertical: true)
    }

    /// `cancels` is the "Later" of the sheet: it turns the proposal down, and hides the line in
    /// the panel. Once the test has run, the left button simply closes.
    private func buttons<B: View>(cancels: Bool = true, @ViewBuilder _ extra: () -> B) -> some View {
        HStack {
            if cancels {
                Button(Loc.t("Later")) {
                    model.declineThresholdTest(output.key)
                    dismiss()
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .keyboardShortcut(.cancelAction)
            } else {
                Button(Loc.t("Close")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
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
        gate = TestToneGate()
        waitingForQuiet = false
        step = .testing
        playCurrent()
    }

    private func playCurrent() {
        guard case .play(let gain) = search.state else { return }
        // `nil` from the level estimate means the limiter is not running, not that a sound plays:
        // the gate lets the tone through there, rather than blocking the test for ever.
        guard gate.mayPlay(otherSoundPlaying: model.liveLevelDB().map { $0 > 0 }, now: Date()) else {
            waitingForQuiet = true
            retryWhenQuiet()
            return
        }
        waitingForQuiet = false
        guard let real = tone?.play(frequency: ThresholdCalibration.frequencies[index], gain: gain) else {
            finishTone()
            step = .failed(Loc.t("The sound output changed: the test was stopped."))
            return
        }
        played = real
        announce(beepLine)
    }

    private func retryWhenQuiet() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard case .testing = step, waitingForQuiet else { return }
            playCurrent()
        }
    }

    /// Each beep is announced, or the test cannot be done without seeing the screen.
    private func announce(_ value: String) {
        if #available(macOS 14, *) {
            AccessibilityNotification.Announcement(value).post()
        } else {
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                 userInfo: [.announcement: value,
                                            .priority: NSAccessibilityPriorityLevel.high.rawValue])
        }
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


/// One of the sheet's two answers: a capsule tinted with the app's blue, its words in the paired
/// blue of `AuriculaAccent.hintButton`. Drawn here instead of left to the system style: on a
/// sheet, `.bordered` came out plain grey, which the capture showed, and no tint reached the
/// words.
///
/// The tint is 7 %, not the 14 % of the mockup: at 14 % the words fell to 4.2:1 on a light
/// sheet, under the 4.5:1 this size of text needs, and the rule is to lower the tint, not the text. At
/// 7 % the measured ratio is 4.55:1 on a light sheet background (236 grey), 5.41:1 on white and
/// 5.31:1 in the dark appearance. Pressing shrinks the capsule instead of darkening it, so the
/// ratio never drops while a press is held.
private struct TintedCapsuleButtonStyle: ButtonStyle {
    private static let tint = 0.07

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minWidth: 140, minHeight: 44, alignment: .leading)
            .background(AuriculaAccent.color.opacity(Self.tint), in: Capsule())
            .foregroundStyle(AuriculaAccent.hintButton)
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}
