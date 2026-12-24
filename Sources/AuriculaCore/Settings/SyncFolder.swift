// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// What the user was told and chose on this Mac. Level test results are health data: their switch
/// is shown on, and nothing leaves the Mac before the user has pressed "Continue".
public struct SyncChoice: Equatable, Sendable {
    public var answered: Bool
    public var levelTests: Bool
    public init(answered: Bool, levelTests: Bool?) {
        self.answered = answered
        self.levelTests = levelTests ?? true
    }
}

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

    /// Nil, with the folder left untouched, until the user has answered.
    public func sync(_ local: SettingsStore, choice: SyncChoice) throws -> SyncResult? {
        guard choice.answered else { return nil }
        return try sync(local, includeAudiograms: choice.levelTests)
    }

    /// Reads, merges and writes back. A damaged file is set aside and never replaces the local settings.
    public func sync(_ local: SettingsStore, includeAudiograms: Bool) throws -> SyncResult {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        var result = SyncResult(store: local, pending: [])
        var existing: Data?
        var unchanged = false
        var read: SyncDocument?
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
                read = document
            } else {
                try data.write(to: damaged, options: .atomic)
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var document = SyncDocument(result.store, includeAudiograms: includeAudiograms)
        if let read {
            // Switched off, this Mac sends none of its tests, and leaves what the others sent.
            if !includeAudiograms {
                for i in document.outputs.indices {
                    document.outputs[i].audiograms = read.outputs.first { $0.key == document.outputs[i].key }?.audiograms
                }
            }
            unchanged = document.sameSettings(as: read)
        }
        let data = try encoder.encode(document)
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
