// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The build numbers of Auricula and the rules they follow, read from `Resources/build-history.txt`.
///
/// Two versions once went out as build 12 (0.2.8 and 0.2.9), and nothing could tell their binaries
/// apart. Since 26 December 2026 a published version takes a build number no other version has,
/// larger than the one before, and the file that records it is the only place that counts.
public enum BuildHistory {
    public struct Entry: Equatable {
        public let version: String
        public let build: Int
        /// True for a number given under the rule, false for one that came before it.
        public let current: Bool

        public init(version: String, build: Int, current: Bool) {
            self.version = version
            self.build = build
            self.current = current
        }
    }

    /// Reads the file. Blank lines and lines starting with `#` are comments.
    public static func entries(_ text: String) -> [Entry] {
        text.split(separator: "\n").compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return nil }
            let parts = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard parts.count == 3, let build = Int(parts[1]) else { return nil }
            guard parts[2] == "ancien" || parts[2] == "courant" else { return nil }
            return Entry(version: parts[0], build: build, current: parts[2] == "courant")
        }
    }

    /// Everything wrong with a history, given the version and the build number the app carries.
    ///
    /// Empty means all is well: the app is on the last line, no build number is used twice, none of
    /// the numbers given under the rule repeats one from before it, and they rise.
    public static func problems(_ text: String, version: String, build: Int) -> [String] {
        var problems: [String] = []
        let entries = entries(text)
        guard !entries.isEmpty else { return ["build-history: aucune version lisible"] }

        let older = entries.filter { !$0.current }
        let ruled = entries.filter(\.current)

        var seen: [Int: String] = [:]
        for entry in ruled {
            if let other = seen[entry.build] {
                problems.append("build-history: \(entry.version) et \(other) portent le même numéro \(entry.build)")
            }
            seen[entry.build] = entry.version
        }
        for entry in ruled where older.contains(where: { $0.build == entry.build }) {
            problems.append("build-history: \(entry.version) reprend le numéro \(entry.build), déjà utilisé avant la règle")
        }
        var previous: Entry?
        for entry in ruled {
            if let last = previous, entry.build <= last.build {
                problems.append("build-history: \(entry.version) (build \(entry.build)) ne monte pas après "
                                + "\(last.version) (build \(last.build))")
            }
            previous = entry
        }
        guard let last = entries.last else { return problems }
        if last.version != version || last.build != build || !last.current {
            problems.append("build-history: la dernière ligne (\(last.version), build \(last.build)) ne correspond pas "
                            + "à la version de l'app (\(version), build \(build))")
        }
        return problems
    }
}
