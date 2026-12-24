// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// What to do after the main thread stopped answering: start again, unless that already happened
/// too often lately.
public enum HangRecovery {
    public static let maxRestarts = 3
    public static let window: TimeInterval = 600

    /// `previous` are the dates of earlier restarts. Returns the dates to keep and whether to restart.
    public static func decide(previous: [Date], now: Date) -> (restart: Bool, history: [Date]) {
        let recent = previous.filter { now.timeIntervalSince($0) >= 0 && now.timeIntervalSince($0) < window }
        guard recent.count < maxRestarts else { return (false, recent) }
        return (true, recent + [now])
    }

    /// The main thread's call graph out of a `sample` report: function and library names only,
    /// without the report's header (which holds file paths, so the user's name).
    public static func mainThreadTrace(sampleReport: String, maxLines: Int = 60) -> String {
        var lines: [Substring] = []
        var inGraph = false
        var threads = 0
        for line in sampleReport.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("Call graph:") { inGraph = true; continue }
            guard inGraph else { continue }
            if line.isEmpty || line.hasPrefix("Total number") { break }
            if line.contains(" Thread_") {
                threads += 1
                if threads > 1 { break }
            }
            if line.contains("/Users/") { continue }
            lines.append(line)
            if lines.count == maxLines { break }
        }
        return lines.joined(separator: "\n")
    }
}
