// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import AuriculaCore

/// What the settings say about the iCloud Drive file.
enum SyncStatus: Equatable {
    case off, unanswered, waiting, noICloud, refused, newerVersion, failed
    case synced(Date)

    var text: String {
        switch self {
        case .off: return Loc.t("Off: settings stay on this Mac.")
        case .unanswered: return Loc.t("Nothing is sent until you press Continue.")
        case .waiting: return Loc.t("Waiting for iCloud…")
        case .noICloud: return Loc.t("iCloud Drive is not available: settings stay on this Mac.")
        case .refused: return Loc.t("macOS refused access to iCloud Drive: settings stay on this Mac.")
        case .newerVersion: return Loc.t("The file comes from a newer Auricula: update this Mac.")
        case .failed: return Loc.t("Sync failed: settings stay on this Mac.")
        case .synced(let date):
            return Loc.t("Synced on %@", date.formatted(date: .abbreviated, time: .shortened))
        }
    }
}

extension AppModel {
    private static let syncOffKey = "sync.off"
    private static let syncTestsKey = "sync.levelTests"
    private static let syncPendingKey = "sync.pending"
    private static let syncAnsweredKey = "sync.answered"

    var syncEnabled: Bool {
        get { !defaults.bool(forKey: Self.syncOffKey) }
        set {
            objectWillChange.send()
            defaults.set(!newValue, forKey: Self.syncOffKey)
            if newValue { syncNow() } else { syncStatus = .off }
        }
    }
    /// Level test results are health data: their own switch, sent only once the user has been told.
    var syncLevelTests: Bool {
        get { syncChoice.levelTests }
        set {
            objectWillChange.send()
            defaults.set(newValue, forKey: Self.syncTestsKey)
            syncNow()
        }
    }

    var syncChoice: SyncChoice {
        SyncChoice(answered: defaults.bool(forKey: Self.syncAnsweredKey),
                   levelTests: defaults.object(forKey: Self.syncTestsKey) as? Bool)
    }

    /// "Continue" in the welcome window.
    func answerSync(levelTests: Bool) {
        objectWillChange.send()
        defaults.set(true, forKey: Self.syncAnsweredKey)
        syncLevelTests = levelTests
    }

    func startSync() {
        if let data = defaults.data(forKey: Self.syncPendingKey),
           let saved = try? JSONDecoder().decode([LooserChange].self, from: data) { syncPending = saved }
        syncTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.syncNow() }
        }
        syncNow()
    }

    /// After a change: a few seconds later, so that a slider writes once.
    func syncSoon() {
        pendingSync?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.syncNow() }
        pendingSync = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    /// Reads and writes off the main thread: iCloud Drive can be slow to answer.
    func syncNow() {
        guard live else { return }
        guard syncEnabled else { syncStatus = .off; return }
        let choice = syncChoice
        guard choice.answered else { syncStatus = .unanswered; return }
        let snapshot = store
        syncQueue.async { [weak self] in
            let outcome: Result<SyncResult?, Error> = Result {
                guard let folder = SyncFolder.iCloudDrive(home: FileManager.default.homeDirectoryForCurrentUser)
                else { return nil }
                do {
                    return try folder.sync(snapshot, choice: choice)
                } catch SyncFolder.Failure.notDownloaded {
                    try? FileManager.default.startDownloadingUbiquitousItem(at: folder.file)
                    throw SyncFolder.Failure.notDownloaded
                }
            }
            Task { @MainActor in self?.finishSync(outcome, from: snapshot) }
        }
    }

    private func finishSync(_ outcome: Result<SyncResult?, Error>, from snapshot: SettingsStore) {
        guard syncEnabled else { return }
        switch outcome {
        case .success(.none): syncStatus = .noICloud
        case .success(.some(let result)):
            // Changed while iCloud was answering: start again from the new settings.
            guard store == snapshot else { syncSoon(); return }
            addPending(result.pending)
            if result.store != store {
                applyingSync = true
                store = result.store
                applyingSync = false
            }
            syncStatus = .synced(Date())
        case .failure(let error):
            if let failure = error as? SyncFolder.Failure {
                syncStatus = failure == .newerVersion ? .newerVersion : .waiting
            } else if let code = (error as? CocoaError)?.code,
                      code == .fileReadNoPermission || code == .fileWriteNoPermission {
                syncStatus = .refused
            } else {
                syncStatus = .failed
            }
        }
    }

    private func addPending(_ changes: [LooserChange]) {
        guard !changes.isEmpty else { return }
        var list = syncPending
        for change in changes {
            list.removeAll { $0.target == change.target }
            list.append(change)
        }
        syncPending = list
        savePending()
    }

    private func savePending() {
        if let data = try? JSONEncoder().encode(syncPending) { defaults.set(data, forKey: Self.syncPendingKey) }
    }

    /// The user's answer to a change that would protect less.
    func answerPending(_ change: LooserChange, apply: Bool) {
        syncPending.removeAll { $0 == change }
        savePending()
        if apply { store.accept(change) }
    }

    func restorePreviousSync() {
        guard let folder = SyncFolder.iCloudDrive(home: FileManager.default.homeDirectoryForCurrentUser),
              let previous = folder.previousDocument() else { return }
        store = store.restoring(previous)
    }

    var canRestoreSync: Bool {
        // Demonstration data: the button is shown with the pending change, so it can be photographed.
        guard live else { return !syncPending.isEmpty }
        guard let folder = SyncFolder.iCloudDrive(home: FileManager.default.homeDirectoryForCurrentUser)
        else { return false }
        return FileManager.default.fileExists(atPath: folder.previous.path)
    }

    // MARK: Same headphone under another identifier

    /// The known headphone to ask about for this output, unless the user already said no.
    func sameHeadphone(as key: DeviceKey) -> KnownOutput? {
        differentHeadphones.contains(key) ? nil : store.sameHeadphoneCandidate(for: key)
    }

    func answerSameHeadphone(_ other: DeviceKey, for key: DeviceKey, same: Bool) {
        if same { store.adopt(other, for: key) } else { differentHeadphones.insert(key) }
    }

    func describe(_ change: LooserChange) -> String {
        switch change {
        case .output(let theirs): return Loc.t("Looser limit for %@", theirs.name)
        case .removal(let key, _): return Loc.t("Removal of %@", store.output(key)?.name ?? key.rawValue)
        case .sharedLimit(let value): return Loc.t("Shared limit raised to %@", Loc.decibels(value))
        }
    }
}

extension LooserChange {
    /// What the change is about: a newer one replaces the one waiting.
    var target: String {
        switch self {
        case .output(let o): return o.key.rawValue
        case .removal(let key, _): return key.rawValue
        case .sharedLimit: return String("shared")
        }
    }
}
