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
    }

    /// Reads, merges and writes back. A damaged file is set aside and never replaces the local settings.
    public func sync(_ local: SettingsStore, includeAudiograms: Bool) throws -> SyncResult {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        var result = SyncResult(store: local, pending: [])
        var existing: Data?
        if files.fileExists(atPath: file.path) {
            let data = try Data(contentsOf: file)
            struct Header: Decodable { var version: Int }
            if let header = try? JSONDecoder().decode(Header.self, from: data),
               header.version > SyncDocument.currentVersion { throw Failure.newerVersion }
            if let document = try? JSONDecoder().decode(SyncDocument.self, from: data) {
                result = local.merging(document, includeAudiograms: includeAudiograms)
                existing = data
            } else {
                try data.write(to: damaged, options: .atomic)
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(SyncDocument(result.store, includeAudiograms: includeAudiograms))
        if data != existing {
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
