// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// When a downloaded update may replace the running app: never during sound or a call.
/// The length of the quiet period is our choice, not a sourced value.
public struct UpdateInstallGate: Sendable {
    public static let quietPeriod: TimeInterval = 60
    private var quietSince: Date?

    public init() {}

    /// `nil` means macOS did not answer: treated as busy.
    public mutating func mayInstall(soundPlaying: Bool?, microphoneInUse: Bool?, now: Date) -> Bool {
        guard soundPlaying == false, microphoneInUse == false else {
            quietSince = nil
            return false
        }
        let since = quietSince ?? now
        quietSince = since
        return now.timeIntervalSince(since) >= Self.quietPeriod
    }
}

/// Updates stay off until the app carries both an HTTPS feed and a public signing key.
public enum UpdateConfiguration {
    public static func isUsable(feedURL: String?, publicKey: String?) -> Bool {
        guard let feedURL, let url = URL(string: feedURL), url.scheme == "https", url.host?.isEmpty == false,
              let publicKey, Data(base64Encoded: publicKey)?.count == 32 else { return false }
        return true
    }
}
