// SPDX-License-Identifier: GPL-3.0-or-later

/// A message shown to the user. `format` is the English text and also the localization key;
/// `%@` (or `%1$@`, `%2$@`…) placeholders are replaced by `arguments`. Core stays in English;
/// the app layer translates `format` and renders it with the same arguments.
public struct UserMessage: Equatable, Hashable, Sendable, CustomStringConvertible,
    ExpressibleByStringLiteral {
    public let format: String
    public let arguments: [String]

    public init(_ format: String, _ arguments: String...) {
        self.format = format
        self.arguments = arguments
    }

    public init(stringLiteral value: String) { self.init(value) }

    public var description: String { UserMessage.render(format, arguments) }

    /// Replaces `%@` and `%n$@` placeholders; `%%` gives `%`. No other specifiers are used.
    public static func render(_ format: String, _ arguments: [String]) -> String {
        var out = ""
        var next = 0
        var chars = Array(format)[...]
        while let c = chars.popFirst() {
            guard c == "%" else { out.append(c); continue }
            if chars.first == "%" { chars.removeFirst(); out.append("%"); continue }
            if chars.first == "@" {
                chars.removeFirst()
                out += next < arguments.count ? arguments[next] : ""
                next += 1
                continue
            }
            // Positional form %n$@
            let digits = chars.prefix { $0.isNumber }
            let rest = chars.dropFirst(digits.count)
            if !digits.isEmpty, rest.starts(with: ["$", "@"]), let n = Int(String(digits)) {
                out += (n >= 1 && n <= arguments.count) ? arguments[n - 1] : ""
                chars = rest.dropFirst(2)
                continue
            }
            out.append(c)
        }
        return out
    }

    /// Number of distinct arguments a format uses (for translation checks).
    public static func placeholderCount(_ format: String) -> Int {
        var count = 0, positional = 0
        var chars = Array(format)[...]
        while let c = chars.popFirst() {
            guard c == "%" else { continue }
            if chars.first == "%" { chars.removeFirst(); continue }
            if chars.first == "@" { chars.removeFirst(); count += 1; continue }
            let digits = chars.prefix { $0.isNumber }
            if let n = Int(String(digits)), chars.dropFirst(digits.count).starts(with: ["$", "@"]) {
                positional = max(positional, n)
                chars = chars.dropFirst(digits.count + 2)
            }
        }
        return max(count, positional)
    }
}

/// Errors whose text is shown to the user.
public protocol UserFacingError: Error, CustomStringConvertible {
    var message: UserMessage { get }
}

extension UserFacingError {
    public var description: String { message.description }
}

/// Hex helpers for message arguments.
public func hex8(_ v: UInt8) -> String {
    let s = String(v, radix: 16, uppercase: true)
    return "0x" + (s.count < 2 ? "0" + s : s)
}

public func hex16(_ v: UInt16) -> String {
    let s = String(v, radix: 16, uppercase: true)
    return "0x" + String(repeating: "0", count: max(0, 4 - s.count)) + s
}
