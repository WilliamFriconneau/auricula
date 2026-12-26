// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import SwiftUI
import AuriculaCore

/// "Outputs" pane: one tile per known output, and on the right the settings of the selected one.
struct OutputsPage: View {
    @ObservedObject var model: AppModel
    /// Nil until the user picks a tile: the current output is shown.
    @State private var picked: DeviceKey?

    static let width: CGFloat = 830
    /// 270 pt was too narrow for the longest English values of the settings, which came out
    /// truncated ("Noise cancelling ↔ Tran..."). The window keeps the width of the accepted
    /// mock-up; the extra room comes from the tiles.
    private static let inspectorWidth: CGFloat = 320
    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 3)

    /// Connected first, the current one ahead, then the most recently seen.
    private var sorted: [KnownOutput] {
        model.store.outputs.sorted {
            let a = rank($0), b = rank($1)
            if a != b { return a < b }
            return $0.lastSeen > $1.lastSeen
        }
    }

    private func isConnected(_ key: DeviceKey) -> Bool { model.outputs.contains { $0.key == key } }

    private func rank(_ out: KnownOutput) -> Int {
        out.key == model.outputKey ? 0 : isConnected(out.key) ? 1 : 2
    }

    var body: some View {
        let outputs = sorted
        let selected = outputs.first { $0.key == picked } ?? outputs.first { $0.key == model.outputKey } ?? outputs.first
        // Two entries can carry the same name: those tiles add the day each was last seen, which is
        // the only thing that tells them apart.
        let sharedNames = Set(outputs.map(\.displayName).filter { name in
            outputs.filter { $0.displayName == name }.count > 1
        })
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if outputs.isEmpty {
                        Text(Loc.t("No output seen yet")).foregroundStyle(Color.primary)
                        Text(Loc.t("Connect a headphone or a speaker: it will appear here."))
                            .font(.footnote).foregroundStyle(Color.primary)
                    }
                    LazyVGrid(columns: Self.columns, spacing: 10) {
                        ForEach(outputs) { out in
                            OutputTile(model: model, output: out, connected: isConnected(out.key),
                                       selected: out.key == selected?.key,
                                       showsSeen: sharedNames.contains(out.displayName)) { picked = out.key }
                        }
                    }
                    .focusable()
                    .onMoveCommand { direction in
                        guard let index = outputs.firstIndex(where: { $0.key == selected?.key }) else { return }
                        let (dx, dy) = direction == .left ? (-1, 0) : direction == .right ? (1, 0)
                            : direction == .up ? (0, -1) : (0, 1)
                        picked = outputs[LimiterDisplay.gridIndex(from: index, count: outputs.count,
                                                                  columns: Self.columns.count, dx: dx, dy: dy)].key
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            Group {
                if let selected {
                    OutputInspector(model: model, controller: model.headphones, output: selected,
                                    connected: isConnected(selected.key))
                        // A new identity per output, so no field or alert survives a change of tile.
                        .id(selected.key)
                } else {
                    Color.clear
                }
            }
            .frame(width: Self.inspectorWidth)
        }
    }
}

/// One output: what it is, whether it is the current one, and its limit switch.
private struct OutputTile: View {
    @ObservedObject var model: AppModel
    let output: KnownOutput
    let connected: Bool
    let selected: Bool
    /// Set when another entry carries the same name: the tile then says when it was last seen.
    let showsSeen: Bool
    let select: () -> Void

    private var isCurrent: Bool { output.key == model.outputKey }

    private var status: String {
        isCurrent ? Loc.t("Current output") : connected ? Loc.t("Connected") : Loc.t("Not connected")
    }

    /// The limit switch of this output, or nil when no limit is possible.
    private var limit: Binding<Bool>? {
        if output.isHeadphone && output.canBeHeadphone {
            return Binding(get: { output.limiterEnabled }, set: { model.setLimiter(output.key, $0) })
        }
        if output.canTakeSpeakerLimit && model.volumeIsSettable(output.key) {
            return Binding(get: { output.speakerLimitOn == true }, set: { model.setSpeakerLimit(output.key, $0) })
        }
        return nil
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        ZStack(alignment: .bottomLeading) {
            Button(action: select) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: output.typeSymbol).font(.title2).frame(width: 28, height: 24, alignment: .leading)
                        Spacer()
                        if isCurrent { Image(systemName: "checkmark.circle.fill").foregroundStyle(AuriculaAccent.hintButton) }
                    }
                    .frame(height: 24)
                    Text(output.displayName).font(.headline).lineLimit(2, reservesSpace: true)
                    Text(status).font(.caption).foregroundStyle(Color.primary)
                    if showsSeen {
                        Text(Loc.t("Seen %@", Loc.date(output.lastSeen)))
                            .font(.caption2).foregroundStyle(Color.primary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                // Taller than the five lines it held before: a tile that carries the day it was
                // last seen needs the room, or the switch row is clipped. Raised again for the two
                // lines of the switch label, so that a language that needs them is not cut.
                .frame(maxWidth: .infinity, minHeight: 156, maxHeight: 156, alignment: .topLeading)
                .background(shape.fill(Color.primary.opacity(0.05)))
                .overlay(shape.strokeBorder(selected ? AuriculaAccent.hintButton : Color.primary.opacity(0.15),
                                            style: StrokeStyle(lineWidth: selected ? 2 : 1,
                                                               dash: connected ? [] : [4, 3])))
                .contentShape(shape)
            }
            .accessibilityIdentifier(isCurrent ? "auricula.output.current" : "auricula.output.other")
            .buttonStyle(.plain)
            .accessibilityLabel("\(output.displayName), \(output.typeName), \(status)")
            .accessibilityAddTraits(selected ? .isSelected : [])
            Group {
                if let limit {
                    // One setting, one label: the tile says the words of the inspector, on two lines
                    // when the language needs them. The short word for headphones and the long one
                    // for speakers made one switch into two, and the long one came out cut
                    // ("Limiter le v…", where the English "Limit volume" fitted).
                    let title = Loc.t("Limit volume")
                    Toggle(title, isOn: limit)
                        .controlSize(.mini)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("\(title), \(output.displayName)")
                } else {
                    Text(output.kind == .display ? Loc.t("Not available for a screen") : Loc.t("No limit"))
                        .foregroundStyle(Color.primary)
                }
            }
            .font(.caption)
            .frame(minHeight: 16)
            .padding(10)
        }
    }
}

/// The settings that belong to one output, earbuds settings included.
private struct OutputInspector: View {
    @ObservedObject var model: AppModel
    @ObservedObject var controller: HeadphoneController
    let output: KnownOutput
    @State private var testing = false
    let connected: Bool
    @State private var forgetting = false

    /// The earbuds controller talks to one device: its sections go with that output, and with the
    /// current Bluetooth output so that a failed detection can be run again.
    private var showsEarbuds: Bool {
        guard connected, output.kind == .bluetooth || output.kind == .bluetoothLE else { return false }
        return controller.deviceName == output.name || (output.key == model.outputKey && output.isHeadphone)
    }

    /// What the earbuds' own equalizer does to the sound, and whether it comes from the phone app.
    /// A RACE/YFY device reports only a preset index and a count, with no name and no documented
    /// neutral value, so nothing is said for it.
    private var earbudsEqualizer: (effect: EqualizerStacking.Effect, fromPhoneApp: Bool) {
        guard showsEarbuds, let nothing = controller.nothing, let model = nothing.model,
              let eq = nothing.eqIndex else { return (.unread, false) }
        let equalizer = model.equalizer(eq)
        return (EqualizerStacking.effect(equalizer), EqualizerStacking.warns(equalizer))
    }

    var body: some View {
        ScrollViewReader { proxy in
            form
                // A failed rename writes its message low in the pane: bring it into view whole.
                .onChange(of: controller.renameError) { _ in showRenameError(proxy) }
                .onAppear { showRenameError(proxy) }
        }
    }

    private func showRenameError(_ proxy: ScrollViewProxy) {
        guard controller.renameError != nil else { return }
        // Once the row has been laid out.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            proxy.scrollTo(EarbudsSections.renameErrorID, anchor: .center)
        }
    }

    private var form: some View {
        let earbuds = earbudsEqualizer
        return Form {
            Section {
                LabeledContent(Loc.t("Type")) { Text(output.typeName).foregroundStyle(Color.primary) }
                if let other = model.sameHeadphone(as: output.key) {
                    SameHeadphoneQuestion(model: model, key: output.key, other: other)
                }
                if output.canBeHeadphone && output.kind != .display {
                    Toggle(Loc.t("This is a headphone"),
                           isOn: Binding(get: { output.isHeadphone },
                                         set: { model.setHeadphone(output.key, $0) }))
                }
            } header: {
                Label(output.displayName, systemImage: output.symbol)
            }
            if output.isHeadphone && output.canBeHeadphone { headphoneLimit }
            if output.kind == .display {
                Section {
                    Toggle(isOn: Binding(get: { output.isHeadphone },
                                         set: { model.setScreenHeadphone(output.key, $0) })) {
                        Text(Loc.t("A headphone is plugged into this screen"))
                        Text(Loc.t("The limit then lowers the sound sent to the screen.")).font(.footnote).foregroundStyle(Color.primary)
                    }
                    .accessibilityIdentifier("auricula.output.screenheadphone")
                    if !output.isHeadphone {
                        LabeledContent(Loc.t("Limiter")) { Text(Loc.t("Not available for a screen")).foregroundStyle(Color.primary) }
                    }
                }
            } else if output.canTakeSpeakerLimit {
                speakerLimit
            }
            EqualizerSettings(model: model, output: output,
                              earbudsEqualizerEffect: earbuds.effect,
                              earbudsEqualizerFromPhoneApp: earbuds.fromPhoneApp)
            if showsEarbuds { EarbudsSections(controller: controller) }
            // Not for the current output, nor for the ones that are always there.
            if model.canForget(output.key) {
                Section {
                    Button(Loc.t("Forget This Output…")) { forgetting = true }
                        .accessibilityIdentifier("auricula.output.forget")
                }
            }
        }
        .alert(Loc.t("Forget this output?"), isPresented: $forgetting) {
            Button(Loc.t("Forget"), role: .destructive) { model.forget(output.key) }
            Button(Loc.t("Cancel"), role: .cancel) {}
        } message: {
            Text(Loc.t("It will come back as a new output the next time it is connected."))
        }
    }

    private var headphoneLimit: some View {
        let risk = LimiterDisplay.riskCategory(targetDB: output.targetDB.rounded())
        return Section {
            Toggle(isOn: Binding(get: { output.limiterEnabled }, set: { model.setLimiter(output.key, $0) })) {
                // The words of the tile and of the speaker inspector: one switch does not carry two
                // names, and "Limiteur" alone was also the name of the pane.
                Text(Loc.t("Limit volume"))
                Text(model.limiterWarning(for: output.key)
                     ?? Loc.t("Turns the headphone down to aim for the chosen level.")).font(.footnote).foregroundStyle(Color.primary)
            }
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent(Loc.t("Maximum level")) {
                    Text(Loc.decibels(output.targetDB)).monospacedDigit().foregroundStyle(Color.primary)
                }
                Slider(value: Binding(get: { output.targetDB }, set: { model.setTarget(output.key, $0.rounded()) }),
                       in: AudioSettings.targetRange) { Text(Loc.t("Maximum level")) }
                    .labelsHidden()
                    .accessibilityValue("\(Loc.decibels(output.targetDB)), \(risk.title)")
                RiskLabel(risk: risk, text: risk.title)
                if output.ownTargetDB == true {
                    Button(Loc.t("Use the shared limit (%@)", Loc.decibels(model.store.global.defaultTargetDB))) {
                        model.useSharedTarget(output.key)
                    }
                }
            }
            .disabled(!output.limiterEnabled)
            calibrationRow
            thresholdRow
        }
    }

    private var thresholdRow: some View {
        LabeledContent {
            Button(Loc.t("Test…")) { testing = true }
        } label: {
            Text(Loc.t("Quick level test"))
            Text(output.key == model.store.calibrationReference
                 ? Loc.t("Measures this headphone again, with no comparison: it stays the reference for the others.")
                 : Loc.t("Compares this headphone with your reference headphone."))
                .font(.footnote).foregroundStyle(Color.primary)
            if let last = output.latestAudiogram {
                Text(Loc.t("Last test: %@", Loc.date(last.date))).font(.footnote).foregroundStyle(Color.primary)
            }
        }
        .sheet(isPresented: $testing) { ThresholdSheet(model: model, output: output) }
    }

    /// The level this headphone is estimated to reach at full volume: its own value, and an
    /// estimate of 100 dB until a level test gives one.
    private var calibrationRow: some View {
        let value = output.calibratedMaxDB ?? AudioSettings.defaultCalibration
        return LabeledContent {
            HStack {
                Text(Loc.decibels(value)).monospacedDigit().foregroundStyle(Color.primary)
                Stepper(Loc.t("Estimated level at full volume"),
                        value: Binding(get: { value }, set: { model.setCalibration(output.key, $0) }),
                        in: AudioSettings.calibrationRange, step: 1)
                    .labelsHidden()
                    .accessibilityValue(Loc.decibels(value))
            }
        } label: {
            Text(Loc.t("Estimated level at full volume"))
            Text(calibrationNote(output)).font(.footnote).foregroundStyle(Color.primary)
            if output.kind == .builtIn {
                Text(Loc.t("Headphones plugged into the jack may share this value: macOS does not always tell them apart.")).font(.footnote).foregroundStyle(Color.primary)
            }
        }
    }

    /// Why the estimated level is still 100 dB: no test yet, the reference headphone (a first test
    /// makes it the reference for the others and keeps its 100 dB estimate), or a test that has
    /// not given a usable value yet.
    private func calibrationNote(_ output: KnownOutput) -> String {
        let note: String
        if output.calibratedMaxDB != nil {
            note = Loc.t("The level this headphone is estimated to reach at full volume.")
        } else if output.latestAudiogram == nil {
            note = Loc.t("Estimate, not a measurement. 100 dB until a level test is run.")
        } else if model.store.calibrationReference == output.key {
            note = Loc.t("Estimate, not a measurement. 100 dB: this headphone is the reference for the others.")
        } else {
            note = Loc.t("Estimate, not a measurement. 100 dB until a level test gives a value.")
        }
        // Keep the number and its unit on the same line in the narrow inspector.
        return note.replacingOccurrences(of: "100 dB", with: "100\u{00A0}dB")
    }

    @ViewBuilder private var speakerLimit: some View {
        Section {
            if model.volumeIsSettable(output.key) {
                Toggle(isOn: Binding(get: { output.speakerLimitOn == true },
                                     set: { model.setSpeakerLimit(output.key, $0) })) {
                    Text(Loc.t("Limit volume"))
                    Text(model.limiterWarning(for: output.key)
                         ?? (output.speakerLimitOn == true
                             ? Loc.t("Keeps the volume at or below this level while Auricula is running.")
                             : Loc.t("Off: no maximum. Turn it on to choose one."))).font(.footnote).foregroundStyle(Color.primary)
                }
                if output.speakerLimitOn == true {
                    Stepper(Loc.t("Maximum volume: %@", Loc.percent(output.speakerPercent)),
                            value: Binding(get: { output.speakerPercent },
                                           set: { model.setSpeakerPercent(output.key, $0) }),
                            in: KnownOutput.speakerPercentRange, step: 5)
                }
            } else {
                LabeledContent(Loc.t("Limiter")) { Text(Loc.t("Volume not adjustable")).foregroundStyle(Color.primary) }
            }
        } footer: {
            if output.speakerLimitOn == true && model.volumeIsSettable(output.key) {
                Text(Loc.t("A percentage of the Mac’s volume, not dB: what you hear depends on the distance.")
                     + (output.kind == .builtIn ? "" : " " + Loc.t("The speaker’s own button stays free.")))
                    .font(.footnote).foregroundStyle(Color.primary)
            }
        }
    }
}
