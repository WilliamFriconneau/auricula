// SPDX-License-Identifier: GPL-3.0-or-later

/// The macOS permissions Auricula really uses, one line each on the Permissions page.
public enum PermissionKind: String, CaseIterable, Identifiable, Sendable {
    case accessibility, bluetooth, systemAudio
    public var id: String { rawValue }
}

public enum PermissionState: Equatable, Sendable {
    case granted, denied, notAsked
    /// macOS gives an app no way to read this one.
    case unreadable
}

public enum PermissionPolicy {
    /// Accessibility only answers yes or no: "no" is shown as not allowed, asked or not.
    public static func accessibility(trusted: Bool) -> PermissionState { trusted ? .granted : .denied }
}
