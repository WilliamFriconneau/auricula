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
                // A switch left on and clickable under "iCloud Drive is not available" contradicts
                // the line the user reads one row below.
                .disabled(model.syncStatus == .noICloud || model.syncStatus == .refused)
            Text(model.syncStatus.text).font(.footnote).foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
            if model.syncStatus == .unanswered {
                Button(Loc.t("Show…")) { PermissionsWindow.show(model: model) }
            }
            Toggle(isOn: Binding(get: { model.syncLevelTests }, set: { model.syncLevelTests = $0 })) {
                Text(Loc.t("Include level tests"))
                Text(Loc.t("These results are health data: they are then copied to your iCloud Drive.")).font(.footnote).foregroundStyle(Color.primary)
            }
            .disabled(!model.syncEnabled)
            ForEach(Array(model.syncPending.enumerated()), id: \.offset) { _, change in
                LabeledContent(model.describe(change)) {
                    Button(Loc.t("Apply")) { model.answerPending(change, apply: true) }
                    // "Keep mine" said nothing about which value it keeps: the shared limit of this
                    // Mac is named, since it is the one the answer leaves in place.
                    Button(Loc.t("Keep Mine (%@)", Loc.decibels(model.store.global.defaultTargetDB))) {
                        model.answerPending(change, apply: false)
                    }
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
        // Two entries can carry the same name: the entry the question asks about is named with
        // the day it was last seen, so the question cannot be read as comparing to itself.
        Text(Loc.t("Is this the same headphone as “%@”, seen %@?", other.displayName,
                    Loc.date(other.lastSeen)))
            .fixedSize(horizontal: false, vertical: true)
        Button(Loc.t("Yes, Use Its Settings")) { model.answerSameHeadphone(other.key, for: key, same: true) }
        Button(Loc.t("No, Another Headphone")) { model.answerSameHeadphone(other.key, for: key, same: false) }
    }
}
