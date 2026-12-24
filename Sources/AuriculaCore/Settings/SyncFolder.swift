// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The file in a synced folder (iCloud Drive for the app, a plain folder in the tests).
public struct SyncFolder: Sendable {
    public var folder: URL
    public init(folder: URL) { self.folder = folder }

    public var file: URL { folder.appendingPathComponent("auricula-settings.json") }
    public var previous: URL { folder.appendingPathComponent("auricula-settings.previous.json") }
    public var damaged: URL { folder.appendingPathComponent("auricula-settings.damaged.json") }

    public enum Failure: Error, Equatable {
        /// Written by a newer version: left untouched.
        case newerVersion
        /// iCloud has the file but has not brought it to this Mac yet.
        case notDownloaded
    }

    /// The app's folder in iCloud Drive; nil when iCloud Drive is not set up on this Mac.
    public static func iCloudDrive(home: URL) -> SyncFolder? {
        let drive = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: drive.path, isDirectory: &isFolder), isFolder.boolValue else {
            return nil
        }
        return SyncFolder(folder: drive.appendingPathComponent("Auricula"))
    }

    /// Reads, merges and writes back. A damaged file is set aside and never replaces the local settings.
    public func sync(_ local: SettingsStore, includeAudiograms: Bool) throws -> SyncResult {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        var result = SyncResult(store: local, pending: [])
        var existing: Data?
        var unchanged = false
        let placeholder = folder.appendingPathComponent("." + file.lastPathComponent + ".icloud")
        if files.fileExists(atPath: placeholder.path) { throw Failure.notDownloaded }
        if files.fileExists(atPath: file.path) {
            let data = try Data(contentsOf: file)
            struct Header: Decodable { var version: Int }
            if let header = try? JSONDecoder().decode(Header.self, from: data),
               header.version > SyncDocument.currentVersion { throw Failure.newerVersion }
            if let document = try? JSONDecoder().decode(SyncDocument.self, from: data) {
                result = local.merging(document, includeAudiograms: includeAudiograms)
                existing = data
                unchanged = SyncDocument(result.store, includeAudiograms: includeAudiograms).sameSettings(as: document)
            } else {
                try data.write(to: damaged, options: .atomic)
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(SyncDocument(result.store, includeAudiograms: includeAudiograms))
        if !unchanged {
            if let existing { try existing.write(to: previous, options: .atomic) }
            try data.write(to: file, options: .atomic)
        }
        return result
    }

    /// The copy kept before the last write, for "Restore".
    public func previousDocument() -> SyncDocument? {
        (try? Data(contentsOf: previous)).flatMap { try? JSONDecoder().decode(SyncDocument.self, from: $0) }
    }
}
