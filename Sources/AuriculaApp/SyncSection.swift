// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AuriculaCore

/// General pane: what is synced, its state, and the changes waiting for an answer.
struct SyncSection: View {
    @ObservedObject var model: AppModel
    @State private var asksRestore = false

    var body: some View {
        Section("iCloud") {
            Toggle(Loc.t("Sync with iCloud Drive"),
                   isOn: Binding(get: { model.syncEnabled }, set: { model.syncEnabled = $0 }))
            Text(model.syncStatus.text).foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
            if model.syncStatus == .unanswered {
                Button(Loc.t("Show…")) { PermissionsWindow.show(model: model) }
            }
            Toggle(isOn: Binding(get: { model.syncLevelTests }, set: { model.syncLevelTests = $0 })) {
                Text(Loc.t("Include level tests"))
                Text(Loc.t("These results are health data: they are then copied to your iCloud Drive.")).foregroundStyle(Color.primary)
            }
            .disabled(!model.syncEnabled)
            ForEach(Array(model.syncPending.enumerated()), id: \.offset) { _, change in
                LabeledContent(model.describe(change)) {
                    Button(Loc.t("Apply")) { model.answerPending(change, apply: true) }
                    Button(Loc.t("Keep Mine")) { model.answerPending(change, apply: false) }
                }
            }
            if model.canRestoreSync {
                Button(Loc.t("Restore Previous Settings…")) { asksRestore = true }
                    .accessibilityIdentifier("auricula.sync.restore")
                    .confirmationDialog(Loc.t("Restore the settings saved before the last sync?"),
                                        isPresented: $asksRestore) {
                        Button(Loc.t("Restore")) { model.restorePreviousSync() }
                        Button(Loc.t("Cancel"), role: .cancel) {}
                    } message: {
                        Text(Loc.t("Limits can become higher than now."))
                    }
            }
        }
    }
}

/// "Is it the same headphone?", for an output another Mac knows under another identifier.
struct SameHeadphoneQuestion: View {
    @ObservedObject var model: AppModel
    let key: DeviceKey
    let other: KnownOutput

    var body: some View {
        Text(Loc.t("Is this the same headphone as “%@”?", other.name))
            .fixedSize(horizontal: false, vertical: true)
        Button(Loc.t("Yes, Use Its Settings")) { model.answerSameHeadphone(other.key, for: key, same: true) }
        Button(Loc.t("No, Another One")) { model.answerSameHeadphone(other.key, for: key, same: false) }
    }
}
