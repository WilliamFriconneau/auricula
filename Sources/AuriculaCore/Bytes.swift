// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

extension Array where Element == UInt8 {
    /// Lower-case hex dump, bytes separated by a space.
    public var hexString: String { map { String(format: "%02x", $0) }.joined(separator: " ") }

    init(uint16LE value: UInt16) { self = [UInt8(value & 0xFF), UInt8(value >> 8)] }

    func uint16LE(at index: Int) -> UInt16? {
        guard index >= 0, index + 1 < count else { return nil }
        return UInt16(self[index]) | (UInt16(self[index + 1]) << 8)
    }
}

/// Parses "05 5a 02 00" or "055a0200" into bytes. Returns nil on invalid input.
public func bytes(fromHex text: String) -> [UInt8]? {
    let clean = text.filter { !$0.isWhitespace }
    guard clean.count % 2 == 0 else { return nil }
    var out: [UInt8] = []
    var idx = clean.startIndex
    while idx < clean.endIndex {
        let next = clean.index(idx, offsetBy: 2)
        guard let b = UInt8(clean[idx..<next], radix: 16) else { return nil }
        out.append(b)
        idx = next
    }
    return out
}
