// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The macOS permissions Auricula really uses, one line each on the Permissions page.
public enum PermissionKind: String, CaseIterable, Identifiable, Sendable {
    case accessibility, bluetooth, systemAudio
    public var id: String { rawValue }
}

public enum PermissionState: String, Equatable, Sendable {
    case granted, denied, notAsked
    /// macOS gives an app no way to read this one.
    case unreadable
}

public enum PermissionPolicy {
    /// Accessibility only answers yes or no: "no" is shown as not allowed, asked or not.
    public static func accessibility(trusted: Bool) -> PermissionState { trusted ? .granted : .denied }
}

/// What the app saw, written down: a permission given or withdrawn in System Settings must leave a
/// line, so one visit to the machine can be checked afterwards without anyone watching it.
///
/// The reading belongs to the app: macOS answers per program, and a separate tool would get its own
/// answer. That is why the trace is written here, by the app that holds the permission.
public enum PermissionJournal {
    /// The state as one word, for the file. The window translates its own labels; a log is read by
    /// whoever checks the machine, in one language, and does not follow the user's choice.
    public static func word(_ state: PermissionState) -> String {
        // The raw value is the case name, in English: a fixed word for the log, never a UI label.
        state.rawValue
    }

    /// One line: the moment, the permission, what the app saw. The state is read every second, so
    /// only a change is written: the whole day would otherwise be 86 400 lines of the same word.
    public static func line(kind: PermissionKind, state: PermissionState, at date: Date,
                            formatter: ISO8601DateFormatter = ISO8601DateFormatter()) -> String {
        "\(formatter.string(from: date)) \(kind.rawValue) \(word(state))"
    }

    /// Whether this reading has to be written: the first one, and every real change.
    public static func isChange(from previous: PermissionState?, to next: PermissionState) -> Bool {
        previous != next
    }
}

/// What a reading of the permissions hands to the interface. The Permissions tab and its
/// keyboard option are read again every second; showing an identical state again would redraw
/// the window for nothing. Only the first reading and a real change are published.
public enum PermissionPublication {
    /// The value to publish, or nil when it is the one already shown.
    public static func changed<T: Equatable>(from shown: T?, to read: T) -> T? {
        shown == read ? nil : read
    }
}
